import 'dart:async';
import 'dart:convert';

import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// Spec `001-auth-port` — additive gap coverage over the untested surface:
/// forced + failed refresh, best-effort sign-out, persistence + default-store
/// semantics, canonical identity mapping, entity contracts, and the module
/// composition root.
void serviceGroups() {
  late FakeAuthProvider provider;
  late MemorySessions store;
  late AuthService auth;
  final context = ZfaContext.root();

  setUp(() {
    provider = FakeAuthProvider(
      signedIn: AuthResult(
        token: _token('access-1', 1_050_000),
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
    test(
      'U1: refreshNow returns the provider\'s fresh token and persists it',
      () async {
        provider.refreshedToken = _token('access-2', 1_500_000);
        _value(await auth.signIn('kimi', _creds(), context));

        final fresh = _value(await auth.refreshNow(context));

        expect(fresh.token.accessToken, 'access-2');
        expect(provider.refreshCalls, 1);
        // The refreshed session was persisted back over the stale one.
        final stored = (await store.listAll(context)).valueOrNull!.single;
        final json =
            jsonDecode(stored.credentials['authJson']!) as Map<String, dynamic>;
        expect(
          (json['token'] as Map<String, dynamic>)['accessToken'],
          'access-2',
        );
      },
    );

    test('U2: currentSession refreshes at the exact window boundary '
        '(now + window == expiresAt)', () async {
      provider.refreshedToken = _token('access-2', 1_500_000);
      _value(await auth.signIn('kimi', _creds(), context));

      // Clock 1_040_000 + window 10_000 == expiresAt 1_050_000 → refresh.
      final boundary = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_040_000,
      );
      final current = _value(
        await boundary.currentSession(
          context: context,
          refreshWindowMs: 10_000,
        ),
      );

      expect(current!.token.accessToken, 'access-2');
      expect(provider.refreshCalls, 1);
    });

    test('U3: a token with expiresAt == null is never refreshed', () async {
      provider.signedIn = AuthResult(
        token: _token('access-1', null),
        subject: 'user-ada',
        email: 'ada@example.com',
      );
      _value(await auth.signIn('kimi', _creds(), context));

      final current = _value(
        await auth.currentSession(
          context: context,
          refreshWindowMs: 1000000000,
        ),
      );

      expect(current!.token.accessToken, 'access-1');
      expect(provider.refreshCalls, 0);
    });

    test('U4: currentSession propagates refresh_failed when the provider '
        'rejects the refresh token', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      provider.refreshError = AuthFailures.refreshFailed('kimi');
      final lateAuth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_100_000,
      );

      final result = await lateAuth.currentSession(context: context);
      expect(result.errorOrNull!.code, 'refresh_failed');
    });

    test('U5: refreshNow propagates refresh_failed when the provider rejects '
        'the refresh token', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      provider.refreshError = AuthFailures.refreshFailed('kimi');

      final result = await auth.refreshNow(context);
      expect(result.errorOrNull!.code, 'refresh_failed');
    });

    test('U6: refreshing a persisted session whose provider is no longer '
        'registered raises unknown_provider', () async {
      _value(await auth.signIn('kimi', _creds(), context));

      // Restart-shaped service: same store, but the kimi provider is gone.
      final revived = AuthService(
        providers: const [],
        sessions: store,
        now: () => 1_100_000,
      );

      final result = await revived.currentSession(context: context);
      expect(result.errorOrNull!.code, 'unknown_provider');
    });

    test(
      'U6b: concurrent refreshes share one provider mint (single-flight)',
      () async {
        provider.refreshedToken = _token('access-2', 1_500_000);
        _value(await auth.signIn('kimi', _creds(), context));

        final lateAuth = AuthService(
          providers: [provider],
          sessions: store,
          now: () => 1_100_000,
        );
        provider.refreshDelay = const Duration(milliseconds: 20);

        // Two callers hit the 401 path at the same time: the second must join
        // the first's mint instead of rotating the refresh token twice.
        final results = await Future.wait([
          lateAuth.currentSession(context: context),
          lateAuth.refreshNow(context),
        ]);

        expect(provider.refreshCalls, 1);
        for (final result in results) {
          expect(result.valueOrNull!.token.accessToken, 'access-2');
        }
      },
    );

    test('U6c: after a refresh, a stale persisted session mints from its own '
        'token, not the refresher\'s stale held one', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      final stale = (await store.listAll(context)).valueOrNull!.single;

      final lateAuth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_100_000,
      );
      provider.refreshedToken = _token('access-2', 1_500_000);
      _value(await lateAuth.currentSession(context: context));

      // The store is rewound to the older session (a stale profile copy).
      await store.save(stale, context);
      provider.refreshedToken = _token('access-3', 1_600_000);
      _value(await lateAuth.currentSession(context: context));

      // The refresher adopted the session's token instead of minting from
      // the token it held from the previous refresh.
      expect(provider.lastRefreshToken, 'access-1');
    });

    test('U6d: a mint settling after signOut is forgotten, never '
        'resurrecting the signed-out session', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      provider.refreshedToken = _token('access-2', 1_500_000);
      final gate = Completer<void>();
      provider.refreshGate = gate;

      // The mint is in flight when the user signs out: it re-adds its bundle
      // to the map _forgetTokens just cleared, so pruning against the (now
      // empty) refresher set must drop it instead of handing it back and
      // re-persisting a session after sign-out.
      final refresh = auth.refreshNow(context);
      await Future<void>.delayed(const Duration(milliseconds: 1));
      _value(await auth.signOut(context));

      gate.complete();
      final result = await refresh;

      expect(result.isErr, isTrue);
      expect((await store.listAll(context)).valueOrNull, isEmpty);
    });
  });

  group('best-effort signOut (FR-004)', () {
    test('U7: signOut still clears the persisted session when the provider\'s '
        'revoke throws', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      provider.revokeThrows = true;

      _value(await auth.signOut(context));

      expect((await store.listAll(context)).valueOrNull, isEmpty);
      expect(_value(await auth.restore(context)), isNull);
    });

    test('U8: signOut with a persisted session whose provider is missing '
        'skips the revoke but still clears', () async {
      _value(await auth.signIn('kimi', _creds(), context));

      // Restart-shaped service: the kimi provider never re-registered.
      final revived = AuthService(sessions: store, now: () => 1_000_000);
      _value(await revived.signOut(context));

      expect(provider.revokeCalls, isEmpty);
      expect((await store.listAll(context)).valueOrNull, isEmpty);
    });

    test('U8b: a throwing revoke is reported through onBestEffortFailure '
        'instead of being swallowed silently', () async {
      final failures = <Object>[];
      final observed = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_000_000,
        onBestEffortFailure: (error, _) => failures.add(error),
      );
      _value(await observed.signIn('kimi', _creds(), context));
      provider.revokeThrows = true;

      _value(await observed.signOut(context));

      expect(failures.single, isA<StateError>());
      expect((await store.listAll(context)).valueOrNull, isEmpty);
    });

    test('U8c: a store delete failure while clearing a corrupt payload is '
        'reported through onBestEffortFailure', () async {
      final corrupt = ThrowingDeleteSessions();
      await corrupt.save(_sessionWithPayload('not-json'), context);
      final failures = <Object>[];
      final observed = AuthService(
        sessions: corrupt,
        now: () => 1_000_000,
        onBestEffortFailure: (error, _) => failures.add(error),
      );

      _value(await observed.signOut(context));

      expect(failures.single, isA<StateError>());
    });

    test('U8d: a typed store delete failure while clearing a corrupt payload '
        'is reported through onBestEffortFailure', () async {
      final corrupt = ErrDeleteSessions();
      await corrupt.save(_sessionWithPayload('not-json'), context);
      final failures = <Object>[];
      final observed = AuthService(
        sessions: corrupt,
        now: () => 1_000_000,
        onBestEffortFailure: (error, _) => failures.add(error),
      );

      _value(await observed.signOut(context));

      expect(failures.single, same(corrupt.deleteFailure));
    });
  });

  group('persistence + default store (FR-005)', () {
    test('U9: with no injected store, sign-in persists to the in-memory '
        'default and restore returns the session', () async {
      final defaultAuth = AuthService(
        providers: [provider],
        now: () => 1_000_000,
      );
      _value(await defaultAuth.signIn('kimi', _creds(), context));

      final restored = _value(await defaultAuth.restore(context));

      expect(restored, isNotNull);
      expect(restored!.identity.subject, 'user-ada');
    });

    test('U10: default-constructed services get isolated in-memory stores — '
        'a second service cannot see the first\'s session', () async {
      final a = AuthService(providers: [provider], now: () => 1_000_000);
      _value(await a.signIn('kimi', _creds(), context));

      final b = AuthService(providers: [provider], now: () => 1_000_000);

      expect(_value(await b.restore(context)), isNull);
    });

    test('U11: re-signing in replaces the previously persisted session '
        '(still exactly one stored session)', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      provider.signedIn = AuthResult(
        token: _token('access-9', 1_050_000),
        subject: 'user-bob',
        email: 'bob@example.com',
      );
      _value(await auth.signIn('kimi', _creds(), context));

      final stored = (await store.listAll(context)).valueOrNull!;
      expect(stored, hasLength(1));
      final json =
          jsonDecode(stored.single.credentials['authJson']!)
              as Map<String, dynamic>;
      expect((json['identity'] as Map<String, dynamic>)['subject'], 'user-bob');
    });

    test('U12: a stored session whose payload lacks the authJson entry reads '
        'as signed out', () async {
      await store.save(_sessionWithoutAuthJson(), context);

      expect(_value(await auth.restore(context)), isNull);
    });

    test('U13: a corrupted authJson payload surfaces a typed boundary failure '
        'instead of silently reading signed-out', () async {
      await store.save(_sessionWithPayload('{"broken"'), context);

      final result = await auth.restore(context);

      expect(result.errorOrNull!.code, 'auth_session_corrupt');
    });

    test('U13b: the persisted snapshot survives the strict session wire '
        'boundary (fromWire of its own toWire)', () async {
      _value(await auth.signIn('kimi', _creds(), context));
      final stored = (await store.listAll(context)).valueOrNull!.single;

      final decoded = SessionSnapshot.fromWire(stored.toWire()).getOrThrow();

      expect(decoded.metadata.id, stored.metadata.id);
      expect(decoded.metadata.profileId, stored.metadata.profileId);
      expect(decoded.credentials['authJson'], stored.credentials['authJson']);
    });
  });

  group('identity mapping (FR-006)', () {
    test('U14: session id is auth-<providerId>-<subject> and displayName '
        'falls back to the subject', () async {
      provider.signedIn = AuthResult(
        token: _token('access-1', 1_050_000),
        subject: 'user-ada',
        email: 'ada@example.com',
        // displayName intentionally omitted.
      );
      final session = _value(await auth.signIn('kimi', _creds(), context));

      expect(session.id, 'auth-kimi-user-ada');
      expect(session.identity.displayName, 'user-ada');
      expect(session.identity.email, 'ada@example.com');
    });

    test('U15: refresh bumps updatedAt to the current clock and keeps '
        'createdAt', () async {
      provider.refreshedToken = _token('access-2', 1_500_000);
      final session = _value(await auth.signIn('kimi', _creds(), context));
      expect(session.createdAt, 1_000_000);
      expect(session.updatedAt, 1_000_000);

      final laterAuth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => 1_200_000,
      );
      final fresh = _value(await laterAuth.refreshNow(context));

      expect(fresh.createdAt, 1_000_000);
      expect(fresh.updatedAt, 1_200_000);
    });
  });

  group('entity contracts (FR-007)', () {
    test('U16: AuthSession (with token + identity) round-trips toJson → '
        'fromJson preserving every field', () {
      final session = _fullSession();

      final back = AuthSession.fromJson(session.toJson()).getOrThrow();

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

    test('U17: copyWith replaces only the given fields, and equality is '
        'field-based', () {
      final session = _fullSession();

      final retokened = session.copyWith(token: _token('access-2', 1_500_000));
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
        session == AuthSession.fromJson(session.toJson()).getOrThrow(),
        isTrue,
      );
    });
  });
}

void moduleGroups() {
  late FakeAuthProvider provider;
  late MemorySessions store;
  final context = ZfaContext.root();

  setUp(() {
    provider = FakeAuthProvider(
      signedIn: AuthResult(
        token: _token('access-1', 1_050_000),
        subject: 'user-ada',
        email: 'ada@example.com',
      ),
    );
    store = MemorySessions();
  });

  group('AuthModule composition root (FR-008)', () {
    test('U18: the module declares its identity and dependency', () {
      final module = AuthModule();
      expect(module.id, 'zuraffa_auth');
      expect(module.dependsOn, {'zuraffa_session'});
    });

    test(
      'U19: start builds the service, stop clears it idempotently',
      () async {
        final module = AuthModule(providers: [provider], sessions: store);
        expect(module.service, isNull);

        _value(await module.start(context));
        expect(module.service, isNotNull);

        await module.stop();
        expect(module.service, isNull);
        // Second stop is a no-op.
        await module.stop();
        expect(module.service, isNull);
      },
    );

    test('U20: registerDescriptors registers the AuthSession descriptor', () {
      final registry = ZfaTypeRegistry();
      AuthModule().registerDescriptors(registry);
      expect(registry.contains('AuthSession'), isTrue);
    });

    test('U21: the module forwards onBestEffortFailure to the service it '
        'starts, so a throwing revoke is reported', () async {
      final failures = <Object>[];
      final module = AuthModule(
        providers: [provider],
        sessions: store,
        onBestEffortFailure: (error, _) => failures.add(error),
      );
      _value(await module.start(context));
      _value(await module.service!.signIn('kimi', _creds(), context));
      provider.revokeThrows = true;

      _value(await module.service!.signOut(context));

      expect(failures.single, isA<StateError>());
    });
  });
}

// ── fixtures ────────────────────────────────────────────────────────────────

/// Unwraps a successful [Result], failing the test on an error.
T _value<T>(Result<T, AppFailure> result) => result.getOrElse(
  () => throw StateError(
    'unexpected failure: '
    '${result.errorOrNull}',
  ),
);

AuthToken _token(String access, int? expiresAt) => AuthToken.fromTrusted(
  accessToken: access,
  refreshToken: 'refresh-1',
  tokenType: 'Bearer',
  expiresAt: expiresAt,
  scope: 'read',
);

AuthCredentials _creds() => AuthCredentials(identifier: 'ada', secret: 'right');

AuthSession _fullSession() => AuthSession.fromTrusted(
  id: 'auth-kimi-user-ada',
  identity: AuthIdentity.fromTrusted(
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

/// A store hand-seeded with a session whose credential payload is shaped by
/// the test (missing `authJson` key, or corrupted JSON) — the shape-mismatch
/// seams.
SessionSnapshot _sessionWithoutAuthJson() => SessionSnapshot.fromTrusted(
  metadata: SessionMeta.fromTrusted(
    id: 'auth',
    type: 'auth',
    origin: 'zuraffa://auth',
    profileId: 'kimi',
    createdAt: 1_000_000,
    updatedAt: 1_000_000,
  ),
  cookies: const <CookieRecord>[],
  partitions: const <StoragePartition>[],
  credentials: const {'notAuth': 'unrelated'},
);

SessionSnapshot _sessionWithPayload(String payload) =>
    SessionSnapshot.fromTrusted(
      metadata: SessionMeta.fromTrusted(
        id: 'auth',
        type: 'auth',
        origin: 'zuraffa://auth',
        profileId: 'kimi',
        createdAt: 1_000_000,
        updatedAt: 1_000_000,
      ),
      cookies: const <CookieRecord>[],
      partitions: const <StoragePartition>[],
      credentials: {'authJson': payload},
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

  /// When set, `refresh` answers this failure instead of a token.
  AppFailure? refreshError;

  /// When true, `signOut` throws (revocation backend down).
  bool revokeThrows = false;

  int refreshCalls = 0;
  final List<String> revokeCalls = [];

  /// The access token handed to the last `refresh`.
  String? lastRefreshToken;

  /// Optional delay inside `refresh`, so concurrent callers overlap.
  Duration refreshDelay = Duration.zero;

  /// When set, `refresh` waits for it, so a test controls exactly when a
  /// mint settles.
  Completer<void>? refreshGate;

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  ) async => Ok(signedIn);

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  ) async {
    refreshCalls += 1;
    lastRefreshToken = token.accessToken;
    final gate = refreshGate;
    if (gate != null) await gate.future;
    if (refreshDelay > Duration.zero) await Future<void>.delayed(refreshDelay);
    final error = refreshError;
    if (error != null) return Err(error);
    return Ok(
      refreshedToken ??
          AuthToken.fromTrusted(
            accessToken: 'access-${refreshCalls + 1}',
            refreshToken: token.refreshToken,
            tokenType: token.tokenType,
            expiresAt: 1_500_000,
            scope: token.scope,
          ),
    );
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext context,
  ) async {
    revokeCalls.add(token.accessToken);
    if (revokeThrows) throw StateError('revoke backend down');
    return const Ok<void, AppFailure>(null);
  }
}

/// A plain in-memory `SessionStorePort` for tests (seedable for
/// shape-mismatch scenarios).
class MemorySessions implements SessionStorePort {
  final Map<String, SessionSnapshot> _sessions = {};

  @override
  Future<Result<void, AppFailure>> save(
    SessionSnapshot snapshot,
    ZfaContext context,
  ) async {
    _sessions[snapshot.metadata.id] = snapshot;
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext context,
  ) async => Ok<SessionSnapshot?, AppFailure>(_sessions[id]);

  @override
  Future<Result<List<SessionSnapshot>, AppFailure>> listAll(
    ZfaContext context,
  ) async => Ok<List<SessionSnapshot>, AppFailure>(
    _sessions.values.toList(growable: false),
  );

  @override
  Future<Result<bool, AppFailure>> delete(
    String id,
    ZfaContext context,
  ) async => Ok<bool, AppFailure>(_sessions.remove(id) != null);
}

/// A store whose deletes fail, so the best-effort cleanup path is exercised.
class ThrowingDeleteSessions extends MemorySessions {
  @override
  Future<Result<bool, AppFailure>> delete(
    String id,
    ZfaContext context,
  ) async => throw StateError('store delete down');
}

/// A store whose deletes answer a typed failure (not a throw), so the
/// `cleared.isErr` best-effort branch is exercised too.
class ErrDeleteSessions extends MemorySessions {
  final AppFailure deleteFailure = AppFailure.storage(
    message: 'store delete down',
    code: 'auth_storage_failed',
  );

  @override
  Future<Result<bool, AppFailure>> delete(
    String id,
    ZfaContext context,
  ) async => Err(deleteFailure);
}
