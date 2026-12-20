import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// Spec `007-firebase-auth-provider` — the Firebase adapter on the
/// `AuthProvider` port: three sign-in methods dispatched over an in-memory
/// gateway (FR-001/002), the vendure-style credential stream (FR-003/004),
/// the token lifecycle (FR-005/006), and the restore + auto-refresh journey
/// through AuthService/zuraffa_session (FR-009).
void main() {
  late FakeFirebaseGateway gateway;
  final context = ZfaContext.root();

  setUp(() {
    gateway = FakeFirebaseGateway();
  });

  FirebaseAuthProvider providerOf(FirebaseSignInMethod method) =>
      FirebaseAuthProvider(gateway: gateway, method: method);

  group('method dispatch + payload mapping (FR-001, FR-002)', () {
    test(
      'anonymous dispatches signInAnonymously and maps the payload',
      () async {
        gateway.responses['signInAnonymously'] = _payload(
          uid: 'anon-1',
          idToken: 'id-anon',
          email: 'anon@example.com',
          expiresAt: 1_500_000,
        );
        final provider = providerOf(FirebaseSignInMethod.anonymous);

        final result = _value(
          await provider.signIn(
            const AuthCredentials(identifier: '', secret: ''),
            context,
          ),
        );

        expect(gateway.calls.single.method, 'signInAnonymously');
        expect(result.subject, 'anon-1');
        expect(result.token.accessToken, 'id-anon');
        expect(result.email, 'anon@example.com');
        expect(provider.kind, AuthProviderKind.anonymous);
        expect(provider.id, 'firebase-anonymous');
      },
    );

    test(
      'google dispatches signInWithGoogle and reports the oauth kind',
      () async {
        gateway.responses['signInWithGoogle'] = _payload(
          uid: 'google-1',
          idToken: 'id-google',
          displayName: 'Ada',
          email: 'ada@example.com',
          expiresAt: 1_500_000,
        );
        final provider = providerOf(FirebaseSignInMethod.google);

        final result = _value(
          await provider.signIn(
            const AuthCredentials(identifier: '', secret: ''),
            context,
          ),
        );

        expect(gateway.calls.single.method, 'signInWithGoogle');
        expect(result.subject, 'google-1');
        expect(result.token.accessToken, 'id-google');
        expect(result.displayName, 'Ada');
        expect(provider.kind, AuthProviderKind.oauth);
        expect(provider.id, 'firebase-google');
      },
    );

    test(
      'apple dispatches signInWithApple with the credentials extras',
      () async {
        gateway.responses['signInWithApple'] = _payload(
          uid: 'apple-1',
          idToken: 'id-apple',
          expiresAt: 1_500_000,
        );
        final provider = providerOf(FirebaseSignInMethod.apple);

        await provider.signIn(
          const AuthCredentials(
            identifier: '',
            secret: '',
            extras: {'nonce': 'raw-nonce'},
          ),
          context,
        );

        expect(gateway.calls.single.method, 'signInWithApple');
        expect(gateway.calls.single.args['nonce'], 'raw-nonce');
      },
    );

    test('a custom id survives (three method instances can coexist)', () {
      final provider = FirebaseAuthProvider(
        gateway: gateway,
        method: FirebaseSignInMethod.apple,
        id: 'firebase-apple-custom',
      );
      expect(provider.id, 'firebase-apple-custom');
    });

    test(
      'a payload without uid or idToken is a typed malformed_response',
      () async {
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        gateway.responses['signInAnonymously'] = {'uid': 'anon-1'};

        final result = await provider.signIn(
          const AuthCredentials(identifier: '', secret: ''),
          context,
        );
        expect(result.errorOrNull!.code, 'malformed_response');
        expect(result.errorOrNull!.isRetryable, isFalse);
      },
    );

    test('gateway typed failures propagate untouched', () async {
      final provider = providerOf(FirebaseSignInMethod.google);
      gateway.errors['signInWithGoogle'] = const FirebaseAuthException(
        'user_cancelled',
        'The Google sign-in was cancelled.',
      );

      final result = await provider.signIn(
        const AuthCredentials(identifier: '', secret: ''),
        context,
      );
      expect(result.errorOrNull!.code, 'user_cancelled');
      expect(result.errorOrNull!, isA<CancelledFailure>());
    });
  });

  group('credential stream (FR-003, FR-004)', () {
    test('the provider is a CredentialStreamProvider (the port extension)', () {
      expect(
        providerOf(FirebaseSignInMethod.anonymous),
        isA<CredentialStreamProvider>(),
      );
    });

    test(
      'listens on credentialChanges and maps the credential snapshot',
      () async {
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        final received = <Object?>[];
        final sub = provider.credentialStream.listen(received.add);
        await _pump();

        expect(gateway.listens.single, 'credentialChanges');

        gateway
          ..emit(_payload(uid: 'anon-1', idToken: 'id-1', expiresAt: 1_500_000))
          ..emit(null); // signed out
        await _pump();

        expect(received, hasLength(2));
        final credential = received[0]! as AuthResult;
        expect(credential.subject, 'anon-1');
        expect(credential.token.accessToken, 'id-1');
        expect(
          received[1],
          isNull,
          reason: 'signed-out arrives as a null element',
        );
        await sub.cancel();
      },
    );

    test('a payload with a null uid or null idToken is signed-out', () async {
      final provider = providerOf(FirebaseSignInMethod.anonymous);
      final received = <Object?>[];
      final sub = provider.credentialStream.listen(received.add);
      await _pump();

      gateway
        ..emit({'uid': 'anon-1'})
        ..emit({'idToken': 'id-only'});
      await _pump();

      expect(received, [isNull, isNull]);
      await sub.cancel();
    });

    test(
      'a re-subscribing listener receives the current credential exactly once',
      () async {
        // The gateway protocol's current-first emission (the real plugins
        // gateway wraps firebase_auth's idTokenChanges, which fires the
        // current user on listen) is what hands the credential to the
        // re-subscribing exchange — the provider must not replay a snapshot
        // on top of it.
        gateway.replayCurrentFirst = true;
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        final first = <Object?>[];
        final sub1 = provider.credentialStream.listen(first.add);
        await _pump();
        gateway.emit(_payload(uid: 'anon-1', idToken: 'id-1'));
        await _pump();
        await sub1.cancel();

        final second = <Object?>[];
        final sub2 = provider.credentialStream.listen(second.add);
        await _pump();

        expect(
          second,
          hasLength(1),
          reason:
              'the gateway replays the current credential first; the '
              'provider must not deliver it a second time',
        );
        expect((second.single! as AuthResult).token.accessToken, 'id-1');
        await sub2.cancel();
      },
    );

    test(
      'a malformed (non-map) event surfaces typed via onError, not as a zone error',
      () async {
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        Object? error;
        final sub = provider.credentialStream.listen(
          (_) {},
          onError: (Object e) => error = e,
        );
        await _pump();

        gateway.emit('not-a-map');
        await _pump();

        expect(
          error,
          isA<AppFailure>().having((e) => e.code, 'code', 'malformed_response'),
        );
        await sub.cancel();
      },
    );

    test('stream errors surface typed, not swallowed', () async {
      final provider = providerOf(FirebaseSignInMethod.anonymous);
      Object? error;
      final sub = provider.credentialStream.listen(
        (_) {},
        onError: (Object e) => error = e,
      );
      await _pump();

      gateway.emitError(
        const FirebaseAuthException(
          'network_request_failed',
          'The network request failed.',
        ),
      );
      await _pump();

      expect(
        error,
        isA<AppFailure>().having(
          (e) => e.code,
          'code',
          'network_request_failed',
        ),
      );
      await sub.cancel();
    });
  });

  group('token lifecycle (FR-005, FR-006)', () {
    test(
      'refresh invokes refreshToken with the current token fields',
      () async {
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        gateway.responses['refreshToken'] = {
          'uid': 'anon-1',
          'idToken': 'id-fresh',
          'expiresAt': 2_000_000,
        };

        final fresh = _value(
          await provider.refresh(_token(accessToken: 'id-stale'), context),
        );

        expect(gateway.calls.single.method, 'refreshToken');
        expect(gateway.calls.single.args['accessToken'], 'id-stale');
        expect(gateway.calls.single.args['forceRefresh'], isTrue);
        expect(fresh.accessToken, 'id-fresh');
        expect(fresh.expiresAt, 2_000_000);
      },
    );

    test(
      'a signed-out refresh surfaces the typed invalid-credentials port error',
      () async {
        final provider = providerOf(FirebaseSignInMethod.anonymous);
        gateway.errors['refreshToken'] = AuthFailures.invalidCredentials(
          'firebase',
        );

        final result = await provider.refresh(
          _token(accessToken: 'id-stale'),
          context,
        );
        expect(result.errorOrNull!.code, 'invalid_credentials');
      },
    );

    test('signOut is best-effort: a throwing gateway never throws', () async {
      final provider = providerOf(FirebaseSignInMethod.anonymous);
      gateway.errors['signOut'] = const FirebaseAuthException(
        'channel_error',
        'The platform call failed.',
      );

      final result = await provider.signOut(
        _token(accessToken: 'id-1'),
        context,
      );
      expect(result.isOk, isTrue);

      expect(gateway.calls.single.method, 'signOut');
    });
  });

  group('restore + auto-refresh journey (FR-009)', () {
    late _SharedSessions store;

    setUp(() {
      store = _SharedSessions();
    });

    test('relaunch restores the same identity without a re-prompt', () async {
      gateway.responses['signInWithGoogle'] = _payload(
        uid: 'google-1',
        idToken: 'id-1',
        email: 'ada@example.com',
        expiresAt: 1_500_000,
      );
      final provider = providerOf(FirebaseSignInMethod.google);
      final boot = AuthService(providers: [provider], sessions: store);

      final session = _value(
        await boot.signIn(
          'firebase-google',
          const AuthCredentials(identifier: '', secret: ''),
          context,
        ),
      );

      // Relaunch: a fresh service over the same store, the provider having
      // performed no further sign-ins.
      final relaunched = AuthService(providers: [provider], sessions: store);
      final restored = _value(await relaunched.restore(context));

      expect(restored, isNotNull);
      expect(restored!.identity.subject, session.identity.subject);
      expect(restored.identity.provider, AuthProviderKind.oauth);
      expect(
        gateway.calls.map((c) => c.method),
        ['signInWithGoogle'],
        reason:
            'restore resolves the identity from the store, never re-prompting',
      );
    });

    test('a session expiring inside the window auto-refreshes', () async {
      gateway.responses['signInWithGoogle'] = _payload(
        uid: 'google-1',
        idToken: 'id-1',
        expiresAt: 1_040_000, // inside the 60s window of the frozen clock
      );
      gateway.responses['refreshToken'] = {
        'uid': 'google-1',
        'idToken': 'id-2',
        'expiresAt': 2_000_000,
      };
      final provider = providerOf(FirebaseSignInMethod.google);
      final clock = 1_000_000;
      final auth = AuthService(
        providers: [provider],
        sessions: store,
        now: () => clock,
      );

      _value(
        await auth.signIn(
          'firebase-google',
          const AuthCredentials(identifier: '', secret: ''),
          context,
        ),
      );

      final current = _value(await auth.currentSession(context: context));

      expect(current!.token.accessToken, 'id-2');
      expect(gateway.calls.map((c) => c.method), [
        'signInWithGoogle',
        'refreshToken',
      ]);
      expect(current.token.expiresAt, 2_000_000);
    });
  });
}

// ── the in-memory test double ────────────────────────────────────────────────

class _GatewayCall {
  final String method;
  final Map<String, Object?> args;
  const _GatewayCall(this.method, this.args);
}

/// Scripts the gateway seam (FR-007): canned responses/errors per method and
/// a broadcast event source for the credential-change stream.
class FakeFirebaseGateway implements FirebaseAuthGateway {
  final responses = <String, Map<String, Object?>>{};
  final errors = <String, Object>{};
  final calls = <_GatewayCall>[];
  final listens = <String>[];

  final _events = StreamController<Object?>.broadcast();

  /// The last [emit]ted event — replayed to fresh listeners when
  /// [replayCurrentFirst] is on.
  Object? _lastEvent;
  bool _hasLastEvent = false;

  /// When true, [events] honors the gateway protocol's current-first
  /// emission (the real plugins gateway wraps firebase_auth's
  /// `idTokenChanges`, which fires the current user on listen): a fresh
  /// listener receives [_lastEvent] before live events. Off by default so
  /// the other tests script a bare live stream.
  bool replayCurrentFirst = false;

  void emit(Object? event) {
    _lastEvent = event;
    _hasLastEvent = true;
    _events.add(event);
  }

  void emitError(Object error) => _events.addError(error);

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    calls.add(_GatewayCall(method, Map<String, Object?>.from(args)));
    final error = errors[method];
    if (error != null) {
      return Err(
        error is AppFailure
            ? error
            : (error as FirebaseAuthException).toFailure(),
      );
    }
    return Ok(responses[method]);
  }

  @override
  Stream<Object?> events(String method, Map<String, Object?> args) {
    listens.add(method);
    if (!replayCurrentFirst || !_hasLastEvent) return _events.stream;
    return Stream.multi((controller) {
      controller.add(_lastEvent);
      final sub = _events.stream.listen(
        controller.add,
        onError: controller.addError,
      );
      controller.onCancel = sub.cancel;
    });
  }
}

class _SharedSessions implements SessionStorePort {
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

// ── helpers ──────────────────────────────────────────────────────────────────

Map<String, Object?> _payload({
  required String uid,
  required String idToken,
  String? email,
  String? displayName,
  int? expiresAt,
}) => {
  'uid': uid,
  'idToken': idToken,
  'email': ?email,
  'displayName': ?displayName,
  'expiresAt': ?expiresAt,
};

AuthToken _token({required String accessToken}) =>
    AuthToken.fromTrusted(accessToken: accessToken, tokenType: 'Bearer');

/// Unwraps a successful [Result], failing the test on an error.
T _value<T>(Result<T, AppFailure> result) => result.getOrElse(
  () => throw StateError(
    'unexpected failure: '
    '${result.errorOrNull}',
  ),
);

Future<void> _pump() => Future<void>.delayed(Duration.zero);
