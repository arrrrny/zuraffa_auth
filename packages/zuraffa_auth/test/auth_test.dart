import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zuraffa_session/zuraffa_session.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';

/// Spec `001-auth-port` — provider plugin contract, token auto-refresh,
/// and session persistence through zuraffa_session (restart survival).
void main() {
  late FakePasswordProvider provider;
  late FileSessionStore sessionStore;
  late AuthService auth;

  setUp(() {
    provider = FakePasswordProvider();
    sessionStore = FileSessionStore(_storeDir());
    auth = AuthService(
      providers: [provider],
      sessions: sessionStore,
      now: () => 1_000_000,
    );
  });

  tearDown(() async {
    final dir = _storeDir();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('signIn', () {
    test('authenticates via the provider and persists the session', () async {
      final session = await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
      );

      expect(session.identity.subject, 'user-ada');
      expect(session.identity.email, 'ada@example.com');
      expect(session.token.accessToken, 'access-1');
      // Persisted through the session port.
      expect(await sessionStore.list(), hasLength(1));
    });

    test('invalid credentials are a typed, recoverable error', () async {
      await expectLater(
        auth.signIn('kimi', AuthCredentials(identifier: 'a', secret: 'wrong')),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'invalid_credentials',
          ),
        ),
      );
      expect(
        await sessionStore.list(),
        isEmpty,
        reason: 'failed sign-ins persist nothing',
      );
    });

    test('an unknown provider is a typed error', () async {
      await expectLater(
        auth.signIn('nope', AuthCredentials(identifier: 'a', secret: 'b')),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'unknown_provider',
          ),
        ),
      );
    });
  });

  group('restore — restart survival (spec US1)', () {
    test(
      'a fresh AuthService over the same store restores the session',
      () async {
        await auth.signIn(
          'kimi',
          AuthCredentials(identifier: 'ada', secret: 'right'),
        );

        // Simulated restart: brand-new service, same store.
        final revived = AuthService(
          providers: [FakePasswordProvider()],
          sessions: sessionStore,
          now: () => 1_000_000,
        );
        final restored = await revived.restore();

        expect(restored, isNotNull);
        expect(restored!.identity.subject, 'user-ada');
        expect(restored.token.accessToken, 'access-1');
      },
    );

    test('no persisted session restores as null', () async {
      expect(await auth.restore(), isNull);
      expect(await auth.currentSession(), isNull);
    });
  });

  group('token refresh', () {
    test('currentSession auto-refreshes an expired token', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
      );
      // provider issues expiresAt = 1_050_000; clock at 1_100_000 is past.
      final lateAuth = AuthService(
        providers: [provider],
        sessions: sessionStore,
        now: () => 1_100_000,
      );

      final current = await lateAuth.currentSession();

      expect(current, isNotNull);
      expect(
        current!.token.accessToken,
        'access-2',
        reason: 'the refreshed token replaces the expired one',
      );
      expect(provider.refreshCalls, 1);
      // The refreshed session is persisted back.
      final restored = await AuthService(
        providers: [provider],
        sessions: sessionStore,
        now: () => 1_100_000,
      ).restore();
      expect(restored!.token.accessToken, 'access-2');
    });

    test('a valid token within the refresh window is left alone', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
      );
      // clock 1_000_000 + 10s window (1_010_000) < expiresAt 1_050_000.
      final current = await auth.currentSession(refreshWindowMs: 10000);

      expect(current!.token.accessToken, 'access-1');
      expect(provider.refreshCalls, 0);
    });

    test('refreshNow throws typed errors when signed out', () async {
      await expectLater(
        auth.refreshNow(),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'not_signed_in'),
        ),
      );
    });
  });

  group('signOut', () {
    test('revokes best-effort and clears the persisted session', () async {
      await auth.signIn(
        'kimi',
        AuthCredentials(identifier: 'ada', secret: 'right'),
      );

      await auth.signOut();

      expect(provider.revokeCalls, hasLength(1));
      expect(await sessionStore.list(), isEmpty);
      expect(await auth.restore(), isNull);
    });

    test('signOut with no session is a no-op', () async {
      await auth.signOut();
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
        );

        final stored = (await sessionStore.list()).single;
        final entry = stored.storage.where((e) => e.key == 'authJson').single;
        final decoded = jsonDecode(entry.value) as Map<String, dynamic>;
        expect(decoded['identity']['subject'], 'user-ada');
        expect(decoded['token']['accessToken'], 'access-1');
      },
    );
  });
}

/// Store dir per test run (FileSessionStore creates subdirectories).
var _storeSeq = 0;
Directory _storeDir() {
  _storeSeq += 1;
  return Directory(
    '/tmp/zuraffa_auth_test_${DateTime.now().millisecondsSinceEpoch}_$_storeSeq',
  );
}

/// A deterministic password provider for tests.
class FakePasswordProvider extends AuthProvider {
  int refreshCalls = 0;
  final List<String> revokeCalls = [];

  @override
  String get id => 'kimi';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async {
    if (credentials.secret != 'right') {
      throw AuthException.invalidCredentials(id);
    }
    return AuthResult(
      token: AuthToken(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        tokenType: 'Bearer',
        expiresAt: 1_050_000,
        scope: null,
      ),
      subject: 'user-${credentials.identifier}',
      email: '${credentials.identifier}@example.com',
    );
  }

  @override
  Future<AuthToken> refresh(AuthToken token) async {
    refreshCalls += 1;
    return AuthToken(
      accessToken: 'access-${refreshCalls + 1}',
      refreshToken: token.refreshToken,
      tokenType: token.tokenType,
      expiresAt: 1_500_000,
      scope: null,
    );
  }

  @override
  Future<void> signOut(AuthToken token) async {
    revokeCalls.add(token.accessToken);
  }
}
