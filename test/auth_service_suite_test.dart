import 'dart:convert';

import 'package:test/test.dart';
import 'package:zikzak_session/zikzak_session.dart';
import 'package:zuraffa/zuraffa.dart' show GetIt;
import 'package:zuraffa_auth/zuraffa_auth.dart';

/// Spec `001-auth-port` — additive gap coverage over the untested surface:
/// forced + failed refresh, best-effort sign-out, persistence + default-store
/// semantics, canonical identity mapping, entity contracts, and the
/// composition root. The shipped suite (`test/auth_test.dart`) is untouched.
void main() {
  late FakeAuthProvider provider;
  late MemorySessions store;
  late AuthService auth;

  setUp(() {
    provider = FakeAuthProvider(
      signedIn: AuthResult(
        token: AuthToken(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          tokenType: 'Bearer',
          expiresAt: 1_050_000,
          scope: null,
        ),
        subject: 'user-ada',
        email: 'ada@example.com',
      ),
    );
    store = MemorySessions();
    auth = AuthService(
      providers: [provider],
      sessions: store,
      now: () => 1_000_000,
    );
  });

  group('forced + failed refresh (FR-002, FR-003)', () {
    test('U1: refreshNow returns the provider\'s fresh token and persists it',
        () async {
      provider.refreshedToken = _token('access-2', 1_500_000);
      await auth.signIn('kimi', _creds());

      final fresh = await auth.refreshNow();

      expect(fresh.token.accessToken, 'access-2');
      expect(provider.refreshCalls, 1);
      // The refreshed session was persisted back over the stale one.
      final stored = (await store.list()).single;
      final json =
          jsonDecode(stored.storage.where((e) => e.key == 'authJson').single.value)
              as Map<String, dynamic>;
      expect(json['token']['accessToken'], 'access-2');
    });

    test(
        'U2: currentSession refreshes at the exact window boundary '
        '(now + window == expiresAt)', () async {
      provider.refreshedToken = _token('access-2', 1_500_000);
      await auth.signIn('kimi', _creds());

      // Clock 1_040_000 + window 10_000 == expiresAt 1_050_000 → refresh.
      final boundary = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_040_000,
      );
      final current = await boundary.currentSession(refreshWindowMs: 10_000);

      expect(current!.token.accessToken, 'access-2');
      expect(provider.refreshCalls, 1);
    });

    test('U3: a token with expiresAt == null is never refreshed', () async {
      provider.signedIn = AuthResult(
        token: _token('access-1', null),
        subject: 'user-ada',
        email: 'ada@example.com',
      );
      await auth.signIn('kimi', _creds());

      final current = await auth.currentSession(refreshWindowMs: 1000000000);

      expect(current!.token.accessToken, 'access-1');
      expect(provider.refreshCalls, 0);
    });

    test(
        'U4: currentSession propagates refresh_failed when the provider '
        'rejects the refresh token', () async {
      await auth.signIn('kimi', _creds());
      provider.refreshError = AuthException.refreshFailed('kimi');
      final lateAuth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_100_000,
      );

      await expectLater(
        lateAuth.currentSession(),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'refresh_failed'),
        ),
      );
    });

    test(
        'U5: refreshNow propagates refresh_failed when the provider rejects '
        'the refresh token', () async {
      await auth.signIn('kimi', _creds());
      provider.refreshError = AuthException.refreshFailed('kimi');

      await expectLater(
        auth.refreshNow(),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'refresh_failed'),
        ),
      );
    });

    test(
        'U6: refreshing a persisted session whose provider is no longer '
        'registered raises unknown_provider', () async {
      await auth.signIn('kimi', _creds());

      // Restart-shaped service: same store, but the kimi provider is gone.
      final revived = AuthService(
        providers: const [],
        sessions: store,
        now: () => 1_100_000,
      );

      await expectLater(
        revived.currentSession(),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'unknown_provider'),
        ),
      );
    });
  });

  group('best-effort signOut (FR-004)', () {
    test(
        'U7: signOut still clears the persisted session when the provider\'s '
        'revoke throws', () async {
      await auth.signIn('kimi', _creds());
      provider.revokeThrows = true;

      await auth.signOut();

      expect(await store.list(), isEmpty);
      expect(await auth.restore(), isNull);
    });

    test(
        'U8: signOut with a persisted session whose provider is missing '
        'skips the revoke but still clears', () async {
      await auth.signIn('kimi', _creds());

      // Restart-shaped service: the kimi provider never re-registered.
      final revived = AuthService(sessions: store, now: () => 1_000_000);
      await revived.signOut();

      expect(provider.revokeCalls, isEmpty);
      expect(await store.list(), isEmpty);
    });
  });

  group('persistence + default store (FR-005)', () {
    test(
        'U9: with no injected store, sign-in persists to the in-memory '
        'default and restore returns the session', () async {
      final defaultAuth = AuthService(
        providers: [provider],
        now: () => 1_000_000,
      );
      await defaultAuth.signIn('kimi', _creds());

      final restored = await defaultAuth.restore();

      expect(restored, isNotNull);
      expect(restored!.identity.subject, 'user-ada');
    });

    test(
        'U10: default-constructed services get isolated in-memory stores — '
        'a second service cannot see the first\'s session', () async {
      final a = AuthService(providers: [provider], now: () => 1_000_000);
      await a.signIn('kimi', _creds());

      final b = AuthService(providers: [provider], now: () => 1_000_000);

      expect(await b.restore(), isNull);
    });

    test(
        'U11: re-signing in replaces the previously persisted session '
        '(still exactly one stored session)', () async {
      await auth.signIn('kimi', _creds());
      provider.signedIn = AuthResult(
        token: _token('access-9', 1_050_000),
        subject: 'user-bob',
        email: 'bob@example.com',
      );
      await auth.signIn('kimi', _creds());

      final stored = await store.list();
      expect(stored, hasLength(1));
      final json = jsonDecode(
        stored.single.storage.where((e) => e.key == 'authJson').single.value,
      ) as Map<String, dynamic>;
      expect(json['identity']['subject'], 'user-bob');
    });

    test(
        'U12: a stored session whose payload lacks the authJson entry reads '
        'as signed out', () async {
      await store.save(_sessionWithoutAuthJson());

      expect(await auth.restore(), isNull);
    });

    test(
        'U13: a corrupted authJson payload surfaces the decode error instead '
        'of silently reading signed-out', () async {
      await store.save(
        _sessionWithPayload('{"broken"'),
      );

      await expectLater(auth.restore(), throwsA(isA<FormatException>()));
    });
  });

  group('identity mapping (FR-006)', () {
    test(
        'U14: session id is auth-<providerId>-<subject> and displayName '
        'falls back to the subject', () async {
      provider.signedIn = AuthResult(
        token: _token('access-1', 1_050_000),
        subject: 'user-ada',
        email: 'ada@example.com',
        // displayName intentionally omitted.
      );
      final session = await auth.signIn('kimi', _creds());

      expect(session.id, 'auth-kimi-user-ada');
      expect(session.identity.displayName, 'user-ada');
      expect(session.identity.email, 'ada@example.com');
    });

    test(
        'U15: refresh bumps updatedAt to the current clock and keeps '
        'createdAt', () async {
      provider.refreshedToken = _token('access-2', 1_500_000);
      final session = await auth.signIn('kimi', _creds());
      expect(session.createdAt, 1_000_000);
      expect(session.updatedAt, 1_000_000);

      provider.refreshedToken = _token('access-2', 1_500_000);
      final laterAuth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_200_000,
      );
      final fresh = await laterAuth.refreshNow();

      expect(fresh.createdAt, 1_000_000);
      expect(fresh.updatedAt, 1_200_000);
    });
  });

  group('entity contracts (FR-007)', () {
    test(
        'U16: AuthSession (with token + identity) round-trips toJson → '
        'fromJson preserving every field', () {
      final session = _fullSession();

      final back = AuthSession.fromJson(session.toJson());

      expect(back.id, 'auth-kimi-user-ada');
      expect(back.identity.id, 'kimi');
      expect(back.identity.provider, AuthProviderKind.oauth);
      expect(back.identity.displayName, 'Ada Lovelace');
      expect(back.identity.email, 'ada@example.com');
      expect(back.identity.subject, 'user-ada');
      expect(back.token.accessToken, 'access-1');
      expect(back.token.refreshToken, 'refresh-1');
      expect(back.token.tokenType, 'Bearer');
      expect(back.token.expiresAt, 1_050_000);
      expect(back.token.scope, 'read');
      expect(back.createdAt, 1_000_000);
      expect(back.updatedAt, 1_000_500);
    });

    test(
        'U17: copyWith replaces only the given fields, and equality is '
        'field-based', () {
      final session = _fullSession();

      final retokened = session.copyWith(
        token: _token('access-2', 1_500_000),
      );
      expect(retokened.token.accessToken, 'access-2');
      expect(retokened.id, session.id);
      expect(retokened.identity, session.identity);
      expect(retokened.createdAt, session.createdAt);
      expect(retokened.updatedAt, session.updatedAt);

      final touched = session.copyWith(updatedAt: 9_999_999);
      expect(touched.updatedAt, 9_999_999);
      expect(touched.createdAt, session.createdAt);
      // Field-based equality: differing in any field is unequal, identical
      // field sets are equal.
      expect(touched == session, isFalse);
      expect(
        session == AuthSession.fromJson(session.toJson()),
        isTrue,
      );
    });
  });

  group('composition root (FR-008)', () {
    test(
        'U18: registerAuthDependencies registers a lazy singleton — repeated '
        'resolution yields the same instance', () async {
      await GetIt.instance.reset();
      registerAuthDependencies(GetIt.instance, providers: [provider]);

      final first = GetIt.instance<AuthService>();
      final second = GetIt.instance<AuthService>();

      expect(identical(first, second), isTrue);
    });
  });
}

// ── fixtures ────────────────────────────────────────────────────────────────

AuthToken _token(String access, int? expiresAt) => AuthToken(
      accessToken: access,
      refreshToken: 'refresh-1',
      tokenType: 'Bearer',
      expiresAt: expiresAt,
      scope: 'read',
    );

AuthCredentials _creds() =>
    AuthCredentials(identifier: 'ada', secret: 'right');

AuthSession _fullSession() => AuthSession(
      id: 'auth-kimi-user-ada',
      identity: AuthIdentity(
        id: 'kimi',
        provider: AuthProviderKind.oauth,
        displayName: 'Ada Lovelace',
        email: 'ada@example.com',
        subject: 'user-ada',
      ),
      token: _token('access-1', 1_050_000),
      createdAt: 1_000_000,
      updatedAt: 1_000_500,
    );

/// A store hand-seeded with a session whose storage payload is shaped by the
/// test (missing `authJson` key, or corrupted JSON) — the shape-mismatch seams.
PortableSession _sessionWithoutAuthJson() => PortableSession(
      id: 'auth',
      name: 'auth:kimi',
      origin: 'zuraffa://auth',
      createdAt: 1_000_000,
      updatedAt: 1_000_000,
      cookies: const [],
      storage: [
        StorageEntry(
          key: 'notAuth',
          value: 'unrelated',
          area: 'localStorage',
          origin: 'zuraffa://auth',
        ),
      ],
    );

PortableSession _sessionWithPayload(String payload) => PortableSession(
      id: 'auth',
      name: 'auth:kimi',
      origin: 'zuraffa://auth',
      createdAt: 1_000_000,
      updatedAt: 1_000_000,
      cookies: const [],
      storage: [
        StorageEntry(
          key: 'authJson',
          value: payload,
          area: 'localStorage',
          origin: 'zuraffa://auth',
        ),
      ],
    );

/// A deterministic, scriptable provider for tests.
class FakeAuthProvider extends AuthProvider {
  FakeAuthProvider({this.id = 'kimi', required this.signedIn});

  @override
  final String id;

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  /// What `signIn` returns for any credential.
  AuthResult signedIn;

  /// What `refresh` returns; defaults to a token derived from the current one.
  AuthToken? refreshedToken;

  /// When set, `refresh` throws this instead of returning.
  Object? refreshError;

  /// When true, `signOut` throws (revocation backend down).
  bool revokeThrows = false;

  int refreshCalls = 0;
  final List<String> revokeCalls = [];

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async => signedIn;

  @override
  Future<AuthToken> refresh(AuthToken token) async {
    refreshCalls += 1;
    final error = refreshError;
    if (error != null) throw error;
    return refreshedToken ??
        AuthToken(
          accessToken: 'access-${refreshCalls + 1}',
          refreshToken: token.refreshToken,
          tokenType: token.tokenType,
          expiresAt: 1_500_000,
          scope: token.scope,
        );
  }

  @override
  Future<void> signOut(AuthToken token) async {
    revokeCalls.add(token.accessToken);
    if (revokeThrows) throw StateError('revoke backend down');
  }
}

/// A plain in-memory `SessionPort` for tests (seedable for shape-mismatch
/// scenarios).
class MemorySessions implements SessionPort {
  final Map<String, PortableSession> _sessions = {};

  @override
  Future<void> save(PortableSession session) async =>
      _sessions[session.id] = session;

  @override
  Future<PortableSession?> load(String id) async => _sessions[id];

  @override
  Future<List<PortableSession>> list() async =>
      _sessions.values.toList(growable: false);

  @override
  Future<bool> delete(String id) async => _sessions.remove(id) != null;
}
