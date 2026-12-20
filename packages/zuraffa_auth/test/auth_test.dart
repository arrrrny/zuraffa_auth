import 'dart:convert';

import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// Spec `001-auth-port` — provider plugin contract, token auto-refresh,
/// and session persistence through zuraffa_session (restart survival).
void main() {
  late FakePasswordProvider provider;
  late InMemorySessionStore sessionStore;
  late AuthService auth;
  final context = ZfaContext.root();

  setUp(() {
    provider = FakePasswordProvider();
    sessionStore = InMemorySessionStore();
    auth = AuthService(
      providers: [provider],
      sessions: sessionStore,
      now: () => 1_000_000,
    );
  });

  group('signIn', () {
    test('authenticates via the provider and persists the session', () async {
      final session = _value(
        await auth.signIn(
          'kimi',
          AuthCredentials(identifier: 'ada', secret: 'right'),
          context,
        ),
      );

      expect(session.identity.subject, 'user-ada');
      expect(session.identity.email, 'ada@example.com');
      expect(session.token.accessToken, 'access-1');
      // Persisted through the session port.
      expect(_value(await sessionStore.listAll(context)), hasLength(1));
    });

    test('invalid credentials are a typed, recoverable error', () async {
      final result = await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'a', secret: 'wrong'),
        context,
      );
      expect(result, isA<Err<AuthSession, AppFailure>>());
      expect(result.errorOrNull!.code, 'invalid_credentials');
      expect(result.errorOrNull!.isRetryable, isFalse);
      expect(
        _value(await sessionStore.listAll(context)),
        isEmpty,
        reason: 'failed sign-ins persist nothing',
      );
    });

    test('an unknown provider is a typed error', () async {
      final result = await auth.signIn(
        'nope',
        AuthCredentials(identifier: 'a', secret: 'b'),
        context,
      );
      expect(result.errorOrNull!.code, 'unknown_provider');
    });
  });

  group('restore — restart survival (spec US1)', () {
    test(
      'a fresh AuthService over the same store restores the session',
      () async {
        await auth.signIn(
          'kimi',
          AuthCredentials(identifier: 'ada', secret: 'right'),
          context,
        );

        // Simulated restart: brand-new service, same store.
        final revived = AuthService(
          providers: [FakePasswordProvider()],
          sessions: sessionStore,
          now: () => 1_000_000,
        );
        final restored = _value(await revived.restore(context));

        expect(restored, isNotNull);
        expect(restored!.identity.subject, 'user-ada');
        expect(restored.token.accessToken, 'access-1');
      },
    );

    test('no persisted session restores as null', () async {
      expect(_value(await auth.restore(context)), isNull);
      expect(_value(await auth.currentSession(context: context)), isNull);
    });
  });

  group('token refresh', () {
    test('currentSession auto-refreshes an expired token', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
        context,
      );
      // provider issues expiresAt = 1_050_000; clock at 1_100_000 is past.
      final lateAuth = AuthService(
        providers: [provider],
        sessions: sessionStore,
        now: () => 1_100_000,
      );

      final current = _value(await lateAuth.currentSession(context: context));

      expect(current, isNotNull);
      expect(
        current!.token.accessToken,
        'access-2',
        reason: 'the refreshed token replaces the expired one',
      );
      expect(provider.refreshCalls, 1);
      // The refreshed session is persisted back.
      final restored = _value(
        await AuthService(
          providers: [provider],
          sessions: sessionStore,
          now: () => 1_100_000,
        ).restore(context),
      );
      expect(restored!.token.accessToken, 'access-2');
    });

    test('a valid token within the refresh window is left alone', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
        context,
      );
      // clock 1_000_000 + 10s window (1_010_000) < expiresAt 1_050_000.
      final current = _value(
        await auth.currentSession(context: context, refreshWindowMs: 10000),
      );

      expect(current!.token.accessToken, 'access-1');
      expect(provider.refreshCalls, 0);
    });

    test('refreshNow answers a typed error when signed out', () async {
      final result = await auth.refreshNow(context);
      expect(result.errorOrNull!.code, 'not_signed_in');
    });
  });

  group('signOut', () {
    test('revokes best-effort and clears the persisted session', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
        context,
      );

      _value(await auth.signOut(context));

      expect(provider.revokeCalls, hasLength(1));
      expect(_value(await sessionStore.listAll(context)), isEmpty);
      expect(_value(await auth.restore(context)), isNull);
    });

    test('signOut with no session is a no-op', () async {
      _value(await auth.signOut(context));
      expect(provider.revokeCalls, isEmpty);
    });
  });

  group('portability of the persisted session', () {
    test(
      'the storage entry is plain JSON — portable across runtimes',
      () async {
        await auth.signIn(
          'kimi',
          AuthCredentials(identifier: 'ada', secret: 'right'),
          context,
        );

        final stored = (_value(await sessionStore.listAll(context))).single;
        final decoded =
            jsonDecode(stored.credentials['authJson']!) as Map<String, dynamic>;
        expect(
          (decoded['identity'] as Map<String, dynamic>)['subject'],
          'user-ada',
        );
        expect(
          (decoded['token'] as Map<String, dynamic>)['accessToken'],
          'access-1',
        );
      },
    );
  });
}

/// Unwraps a successful [Result], failing the test on an error.
T _value<T>(Result<T, AppFailure> result) => result.getOrElse(
  () => throw StateError(
    'unexpected failure: '
    '${result.errorOrNull}',
  ),
);

/// A deterministic password provider for tests.
class FakePasswordProvider extends AuthProvider {
  int refreshCalls = 0;
  final List<String> revokeCalls = [];

  @override
  String get id => 'kimi';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  ) async {
    if (credentials.secret != 'right') {
      return Err(AuthFailures.invalidCredentials(id));
    }
    return Ok(
      AuthResult(
        token: AuthToken.fromTrusted(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          tokenType: 'Bearer',
          expiresAt: 1_050_000,
          scope: null,
        ),
        subject: 'user-${credentials.identifier}',
        email: '${credentials.identifier}@example.com',
      ),
    );
  }

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  ) async {
    refreshCalls += 1;
    return Ok(
      AuthToken.fromTrusted(
        accessToken: 'access-${refreshCalls + 1}',
        refreshToken: token.refreshToken,
        tokenType: token.tokenType,
        expiresAt: 1_500_000,
        scope: null,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext context,
  ) async {
    revokeCalls.add(token.accessToken);
    return const Ok<void, AppFailure>(null);
  }
}
