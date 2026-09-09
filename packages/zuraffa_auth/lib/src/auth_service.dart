import 'dart:convert';

import 'package:zuraffa_session/zuraffa_session.dart';
import 'package:zuraffa/zuraffa.dart';

import 'domain/entities/auth_identity/auth_identity.dart';
import 'domain/entities/auth_session/auth_session.dart';
import 'domain/entities/auth_token/auth_token.dart';
import 'domain/entities/enums/auth_provider_kind.dart';
import 'domain/permission/auth_provider.dart';

export 'domain/permission/auth_provider.dart';

/// The app-facing authentication service: provider plugins + token
/// refresh + session persistence through zuraffa_session (spec 001).
///
/// ```dart
/// final auth = AuthService(
///   providers: [MyPasswordProvider()],
///   sessions: FileSessionStore(storeDir),
/// );
/// final session = await auth.signIn(
///   'kimi', AuthCredentials(identifier: 'ada', secret: 'pw'));
/// // ... after an app restart:
/// final restored = await auth.restore();
/// final fresh = await auth.currentSession(); // auto-refreshed
/// ```
class AuthService {
  /// Registered providers by id.
  final Map<String, AuthProvider> providers;

  /// The portable session store persisting the auth session.
  final SessionPort sessions;

  /// Storage key holding the persisted auth session.
  final String sessionKey;

  static const String _kAuthJson = 'authJson';

  /// Clock for expiry math (epoch ms); injectable for tests.
  final int Function() now;

  AuthService({
    Iterable<AuthProvider> providers = const [],
    SessionPort? sessions,
    this.sessionKey = 'auth',
    int Function()? now,
  }) : providers = {for (final provider in providers) provider.id: provider},
       sessions = sessions ?? _InMemorySessions(),
       now = now ?? _defaultClock;

  // ── sign in / out ───────────────────────────────────────────────────

  /// Authenticates against the provider [providerId] with [credentials],
  /// persists the session, and returns it.
  Future<AuthSession> signIn(
    String providerId,
    AuthCredentials credentials,
  ) async {
    final provider = providers[providerId];
    if (provider == null) {
      throw AuthException.unknownProvider(providerId);
    }
    final result = await provider.signIn(credentials);
    final session = _newSession(providerId, provider.kind, result);
    await _persist(session);
    return session;
  }

  /// Signs out: revokes the token best-effort and clears the persisted
  /// session.
  Future<void> signOut() async {
    final session = await _loadRaw();
    if (session == null) return;
    final provider = providers[session.identity.id];
    if (provider != null) {
      await provider.signOut(session.token).catchError((_) {});
    }
    await sessions.delete(sessionKey);
  }

  // ── current session ────────────────────────────────────────────────

  /// Restores the persisted session after an app restart (no refresh).
  /// Returns the session or `null` when none was persisted.
  Future<AuthSession?> restore() => _loadRaw();

  /// The current session, refreshed when its token is expired or about
  /// to expire within [refreshWindowMs]. Returns `null` when signed out.
  Future<AuthSession?> currentSession({int refreshWindowMs = 60000}) async {
    final session = await _loadRaw();
    if (session == null) return null;
    if (!_needsRefresh(session.token, refreshWindowMs)) {
      return session;
    }
    final refreshed = await _refresh(session);
    await _persist(refreshed);
    return refreshed;
  }

  /// Forces a token refresh now; throws [AuthException.notSignedIn]
  /// when there is no session and [AuthException.refreshFailed] when the
  /// provider rejects the refresh token.
  Future<AuthSession> refreshNow() async {
    final session = await _loadRaw();
    if (session == null) throw AuthException.notSignedIn();
    final refreshed = await _refresh(session);
    await _persist(refreshed);
    return refreshed;
  }

  // ── internals ──────────────────────────────────────────────────────

  AuthSession _newSession(
    String providerId,
    AuthProviderKind kind,
    AuthResult result,
  ) {
    final stamp = now();
    return AuthSession(
      id: 'auth-$providerId-${result.subject}',
      identity: AuthIdentity(
        id: providerId,
        provider: kind,
        displayName: result.displayName ?? result.subject,
        email: result.email,
        subject: result.subject,
      ),
      token: result.token,
      createdAt: stamp,
      updatedAt: stamp,
    );
  }

  bool _needsRefresh(AuthToken token, int refreshWindowMs) {
    final expiresAt = token.expiresAt;
    if (expiresAt == null) return false;
    return now() + refreshWindowMs >= expiresAt;
  }

  Future<AuthSession> _refresh(AuthSession session) async {
    final providerId = session.identity.id;
    final provider = providers[providerId];
    if (provider == null) {
      throw AuthException.unknownProvider(providerId);
    }
    final freshToken = await provider.refresh(session.token);
    return session.copyWith(token: freshToken, updatedAt: now());
  }

  Future<AuthSession?> _loadRaw() async {
    final stored = await sessions.load(sessionKey);
    if (stored == null) return null;
    final entry = stored.storage.where((e) => e.key == _kAuthJson).firstOrNull;
    if (entry == null) return null;
    return _sessionFromPayload(jsonDecode(entry.value) as Map<String, dynamic>);
  }

  Future<void> _persist(AuthSession session) async {
    await sessions.save(
      PortableSession(
        id: sessionKey,
        name: 'auth:${session.identity.id}',
        origin: 'zuraffa://auth',
        createdAt: session.createdAt,
        updatedAt: session.updatedAt,
        cookies: const [],
        storage: [
          StorageEntry(
            key: _kAuthJson,
            value: jsonEncode(session.toJson()),
            area: 'localStorage',
            origin: 'zuraffa://auth',
          ),
        ],
      ),
    );
  }

  AuthSession _sessionFromPayload(Map<String, dynamic> payload) {
    return AuthSession.fromJson(payload);
  }
}

/// In-memory default session store (tests / signed-out-by-default apps).
class _InMemorySessions implements SessionPort {
  final Map<String, PortableSession> _sessions = {};

  @override
  Future<void> save(PortableSession session) async {
    _sessions[session.id] = session;
  }

  @override
  Future<PortableSession?> load(String id) async => _sessions[id];

  @override
  Future<List<PortableSession>> list() async =>
      _sessions.values.toList(growable: false);

  @override
  Future<bool> delete(String id) async => _sessions.remove(id) != null;
}

int _defaultClock() => DateTime.now().millisecondsSinceEpoch;

/// Registers the auth stack onto [getIt].
void registerAuthDependencies(
  GetIt getIt, {
  Iterable<AuthProvider> providers = const [],
  SessionPort? sessions,
}) {
  getIt.registerLazySingleton<AuthService>(
    () => AuthService(providers: providers, sessions: sessions),
  );
}
