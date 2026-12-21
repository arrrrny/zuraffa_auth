import 'dart:convert';

import 'package:zuraffa_core/zuraffa_core.dart';

import 'domain/entities/auth_identity/auth_identity.dart';
import 'domain/entities/auth_session/auth_session.dart';
import 'domain/entities/auth_token/auth_token.dart';
import 'domain/entities/enums/auth_provider_kind.dart';
import 'domain/permission/auth_provider.dart';
import 'session/session_compat.dart';

export 'domain/permission/auth_provider.dart';

/// The app-facing authentication service: provider plugins + token
/// refresh + session persistence through zuraffa_session (spec 001).
///
/// Every method is a capability-port call: it takes the trailing
/// [ZfaContext] and answers a typed [Result] carrying an [AppFailure] on
/// error, so a caller never has to catch a raw exception.
///
/// ```dart
/// final auth = AuthService(
///   providers: [MyPasswordProvider()],
///   sessions: SecureSessionFileStore(root: dir, secrets: storage),
/// );
/// final result = await auth.signIn(
///   'kimi', AuthCredentials(identifier: 'ada', secret: 'pw'), context);
/// ```
class AuthService {
  /// Registered providers by id.
  final Map<String, AuthProvider> providers;

  /// The secure session store persisting the auth session (zuraffa_session
  /// v8 `SessionStorePort`).
  final SessionStorePort sessions;

  /// Storage key holding the persisted auth session.
  final String sessionKey;

  static const String _kAuthJson = 'authJson';

  /// Clock for expiry math (epoch ms); injectable for tests.
  final int Function() now;

  /// Observes a best-effort cleanup failure (provider revocation, or clearing
  /// a corrupt payload) that must not block sign-out. Null by default.
  final void Function(Object error, StackTrace stackTrace)? onBestEffortFailure;

  /// Single-flight refresh per provider (zuraffa_core#346): concurrent
  /// refreshes of one session join a single provider mint instead of rotating
  /// the refresh token twice.
  final Map<String, ZfaTokenRefresher> _refreshers = {};

  /// The full bundle behind every access token this service saw - the
  /// session's own, and each successful mint's. [ZfaTokenRefresher] shares
  /// only the access-token string across joined callers, so this recovers the
  /// bundle they all answer and hands the mint the exact stale token it names.
  final Map<String, AuthToken> _knownTokens = {};

  AuthService({
    Iterable<AuthProvider> providers = const [],
    SessionStorePort? sessions,
    this.sessionKey = 'auth',
    int Function()? now,
    this.onBestEffortFailure,
  }) : providers = {for (final provider in providers) provider.id: provider},
       sessions = sessions ?? InMemorySessionStore(),
       now = now ?? _defaultClock;

  // ── sign in / out ───────────────────────────────────────────────────

  /// Authenticates against the provider [providerId] with [credentials],
  /// persists the session, and returns it.
  Future<Result<AuthSession, AppFailure>> signIn(
    String providerId,
    AuthCredentials credentials,
    ZfaContext context,
  ) async {
    final provider = providers[providerId];
    if (provider == null) {
      return Err(AuthFailures.unknownProvider(providerId));
    }
    final signedIn = await provider.signIn(credentials, context);
    final result = signedIn.valueOrNull;
    if (result == null) {
      return Err(signedIn.errorOrNull ?? AuthFailures.notSignedIn());
    }
    final session = _newSession(providerId, provider.kind, result);
    final persisted = await _persist(session, context);
    return persisted.map((_) => session);
  }

  /// Signs out: revokes the token best-effort and clears the persisted
  /// session.
  Future<Result<void, AppFailure>> signOut(ZfaContext context) async {
    final loaded = await _loadRaw(context);
    final session = loaded.valueOrNull;
    if (session == null) {
      _forgetTokens();
      // A failed load (corrupt payload or a store error) still leaves the
      // persisted payload behind: clear it best-effort so sign-out is not a
      // silent no-op.
      if (loaded.isErr) {
        try {
          final cleared = await sessions.delete(sessionKey, context);
          if (cleared.isErr) {
            onBestEffortFailure?.call(cleared.errorOrNull!, StackTrace.current);
          }
        } on Object catch (error, stackTrace) {
          onBestEffortFailure?.call(error, stackTrace);
        }
      }
      return const Ok<void, AppFailure>(null);
    }
    final provider = providers[session.identity.id];
    if (provider != null) {
      // Best-effort revocation: the provider's failure (a typed Err or a
      // thrown error) never blocks the local sign-out.
      try {
        await provider.signOut(session.token, context);
      } on Object catch (error, stackTrace) {
        onBestEffortFailure?.call(error, stackTrace);
      }
    }
    _forgetTokens();
    try {
      final cleared = await sessions.delete(sessionKey, context);
      if (cleared.isErr) return Err(cleared.errorOrNull!);
    } on Object catch (e) {
      return Err(_storageFailure(e));
    }
    return const Ok<void, AppFailure>(null);
  }

  // ── current session ────────────────────────────────────────────────

  /// Restores the persisted session after an app restart (no refresh).
  /// Answers `null` when none was persisted.
  Future<Result<AuthSession?, AppFailure>> restore(ZfaContext context) =>
      _loadRaw(context);

  /// The current session, refreshed when its token is expired or about
  /// to expire within [refreshWindowMs]. Answers `null` when signed out.
  Future<Result<AuthSession?, AppFailure>> currentSession({
    int refreshWindowMs = 60000,
    required ZfaContext context,
  }) async {
    final loaded = await _loadRaw(context);
    final session = loaded.valueOrNull;
    if (session == null) return loaded;
    if (!_needsRefresh(session.token, refreshWindowMs)) {
      return loaded;
    }
    final refreshed = await _refresh(session, context);
    if (refreshed.isErr) {
      return Err(refreshed.errorOrNull!);
    }
    final persisted = await _persist(refreshed.valueOrNull!, context);
    if (persisted.isErr) return Err(persisted.errorOrNull!);
    return Ok<AuthSession?, AppFailure>(refreshed.valueOrNull);
  }

  /// Forces a token refresh now; answers
  /// [AuthFailures.notSignedIn] when there is no session and
  /// `refresh_failed` when the provider rejects the refresh token.
  Future<Result<AuthSession, AppFailure>> refreshNow(ZfaContext context) async {
    final loaded = await _loadRaw(context);
    final session = loaded.valueOrNull;
    if (session == null) return Err(AuthFailures.notSignedIn());
    final refreshed = await _refresh(session, context);
    if (refreshed.isErr) return refreshed;
    final persisted = await _persist(refreshed.valueOrNull!, context);
    if (persisted.isErr) return Err(persisted.errorOrNull!);
    return refreshed;
  }

  // ── internals ──────────────────────────────────────────────────────

  AuthSession _newSession(
    String providerId,
    AuthProviderKind kind,
    AuthResult result,
  ) {
    final stamp = now();
    return AuthSession.fromTrusted(
      id: 'auth-$providerId-${result.subject}',
      identity: AuthIdentity.fromTrusted(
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

  Future<Result<AuthSession, AppFailure>> _refresh(
    AuthSession session,
    ZfaContext context,
  ) async {
    final providerId = session.identity.id;
    final provider = providers[providerId];
    if (provider == null) {
      return Err(AuthFailures.unknownProvider(providerId));
    }
    final refresher = _refresherFor(session, context);
    final minted = await refresher.refresh();
    _pruneKnownTokens();
    switch (minted) {
      case Err<String, AppFailure>(:final failure):
        return Err(failure);
      case Ok<String, AppFailure>(:final value):
        final token = _knownTokens[value];
        if (token == null) return Err(AuthFailures.refreshFailed(providerId));
        return Ok(session.copyWith(token: token, updatedAt: now()));
    }
  }

  /// The single-flight refresher for [session]'s provider, created on first
  /// use and re-seeded whenever the held token is not the session's.
  ZfaTokenRefresher _refresherFor(AuthSession session, ZfaContext context) {
    final providerId = session.identity.id;
    final provider = providers[providerId]!;
    _knownTokens[session.token.accessToken] = session.token;
    final existing = _refreshers[providerId];
    if (existing != null) {
      if (existing.currentToken != session.token.accessToken) {
        existing.adopt(session.token.accessToken);
      }
      return existing;
    }
    return _refreshers[providerId] = ZfaTokenRefresher(
      initialToken: session.token.accessToken,
      mint: (staleToken) async {
        // The refresher can outlive the session it was created from: on a
        // cache miss read the session currently persisted, not the captured
        // one, so the provider never sees a superseded token bundle.
        final stale =
            _knownTokens[staleToken] ??
            (await _loadRaw(context)).valueOrNull?.token ??
            session.token;
        final result = await provider.refresh(stale, context);
        final token = result.valueOrNull;
        if (token == null) {
          return Err(
            result.errorOrNull ?? AuthFailures.refreshFailed(providerId),
          );
        }
        _knownTokens[token.accessToken] = token;
        return Ok(token.accessToken);
      },
    );
  }

  /// Keeps [_knownTokens] to the bundles the refreshers still hold: a
  /// superseded mint is dropped as soon as its replacement settles.
  void _pruneKnownTokens() {
    final live = _refreshers.values
        .map((refresher) => refresher.currentToken)
        .whereType<String>()
        .toSet();
    _knownTokens.removeWhere((accessToken, _) => !live.contains(accessToken));
  }

  /// Drops every in-memory token bundle: sign-out must not leave refresh
  /// tokens behind for the service's lifetime.
  void _forgetTokens() {
    _refreshers.clear();
    _knownTokens.clear();
  }

  Future<Result<AuthSession?, AppFailure>> _loadRaw(ZfaContext context) async {
    try {
      final loaded = await sessions.load(sessionKey, context);
      if (loaded.isErr) return Err(loaded.errorOrNull!);
      final snapshot = loaded.valueOrNull;
      if (snapshot == null) return const Ok<AuthSession?, AppFailure>(null);
      final raw = snapshot.credentials[_kAuthJson];
      if (raw == null) return const Ok<AuthSession?, AppFailure>(null);
      final decoded = AuthSession.fromWire(
        jsonDecode(raw) as Map<String, Object?>,
      );
      return decoded.fold<Result<AuthSession?, AppFailure>>(
        (session) => Ok(session),
        (error) => Err(
          AppFailure.boundaryViolation(
            message:
                'The persisted auth session is malformed: ${error.targetType}',
            violations: error.violations,
            code: 'auth_session_corrupt',
          ),
        ),
      );
    } on FormatException catch (e) {
      return Err(
        AppFailure.boundaryViolation(
          message: 'The persisted auth session is not valid JSON: ${e.message}',
          violations: const [],
          code: 'auth_session_corrupt',
        ),
      );
    } on Object catch (e) {
      return Err(_storageFailure(e));
    }
  }

  Future<Result<void, AppFailure>> _persist(
    AuthSession session,
    ZfaContext context,
  ) async {
    try {
      final saved = await sessions.save(
        SessionSnapshot.fromTrusted(
          metadata: SessionMeta.fromTrusted(
            id: sessionKey,
            type: 'auth',
            origin: 'zuraffa://auth',
            profileId: session.identity.id,
            createdAt: session.createdAt,
            updatedAt: session.updatedAt,
          ),
          cookies: const <CookieRecord>[],
          partitions: const <StoragePartition>[],
          credentials: {_kAuthJson: jsonEncode(session.toWire())},
        ),
        context,
      );
      if (saved.isErr) return Err(saved.errorOrNull!);
      return const Ok<void, AppFailure>(null);
    } on Object catch (e) {
      return Err(_storageFailure(e));
    }
  }

  AppFailure _storageFailure(Object error) {
    // A platform store may already answer a typed failure (e.g. the iOS
    // keychain's `invalid_policy`): keep its specific code instead of
    // flattening it into `auth_storage_failed`.
    if (error is AppFailure) return error;
    return AppFailure.storage(
      message: 'The auth session store failed: $error',
      code: 'auth_storage_failed',
    );
  }
}

int _defaultClock() => DateTime.now().millisecondsSinceEpoch;
