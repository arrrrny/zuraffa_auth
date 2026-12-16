import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// Spec `007-firebase-auth-provider` — the federated adapter's envelope and
/// taxonomy over the injected seams (FR-008): decode, typed failures,
/// timeout, event-stream typing, the plugin-error code mapping, and the
/// composition root registering the three method instances.
void main() {
  late _ScriptedInvoke invoke;
  late _ScriptedListen listen;
  late FirebaseAuthChannel channel;

  setUp(() {
    invoke = _ScriptedInvoke();
    listen = _ScriptedListen();
    channel = FirebaseAuthChannel(invoke: invoke.call, listen: listen.events);
  });

  group('envelope decode (FR-008)', () {
    test('a success payload decodes to the returned map', () async {
      invoke.responses['signInAnonymously'] = {
        'uid': 'anon-1',
        'idToken': 'id-1',
      };

      final payload = await channel.call('signInAnonymously', const {});

      expect(payload.valueOrNull, {'uid': 'anon-1', 'idToken': 'id-1'});
    });

    test('an error payload surfaces as the adapter\'s typed failure', () async {
      invoke.responses['signInWithGoogle'] = {
        'error': {'code': 'user_cancelled', 'message': 'cancelled by user'},
      };

      await expectLater(
        channel.call('signInWithGoogle', const {}),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>()
                .having((e) => e.code, 'code', 'user_cancelled')
                .having((e) => e.isRetryable, 'retryable', isFalse),
          ),
        ),
      );
    });

    test(
      'a thrown transport failure surfaces as typed channel_error',
      () async {
        invoke.errors['signOut'] = StateError('transport down');

        await expectLater(
          channel.call('signOut', const {}),
          completion(
            isA<Result<Object?, AppFailure>>().having(
              (r) => r.errorOrNull,
              'failure',
              isA<AppFailure>()
                  .having((e) => e.code, 'code', 'channel_error')
                  .having((e) => e.isRetryable, 'retryable', isTrue),
            ),
          ),
        );
      },
    );

    test(
      'a call past the timeout window surfaces as recoverable timeout',
      () async {
        final slow = _ScriptedInvoke(hang: const {'refreshToken'});
        final impatient = FirebaseAuthChannel(
          invoke: slow.call,
          listen: listen.events,
          timeout: const Duration(milliseconds: 30),
        );

        await expectLater(
          impatient.call('refreshToken', const {}),
          completion(
            isA<Result<Object?, AppFailure>>().having(
              (r) => r.errorOrNull,
              'failure',
              isA<AppFailure>()
                  .having((e) => e.code, 'code', 'timeout')
                  .having((e) => e.isRetryable, 'recoverable', isTrue),
            ),
          ),
        );
      },
    );
  });

  group('error taxonomy (FR-008)', () {
    for (final entry in {
      'user_cancelled': isFalse,
      'network_request_failed': isTrue,
      'too_many_requests': isTrue,
    }.entries) {
      test('${entry.key} retryability matches the taxonomy', () async {
        invoke.responses['signInWithApple'] = {
          'error': {'code': entry.key, 'message': 'taxonomy'},
        };

        await expectLater(
          channel.call('signInWithApple', const {}),
          completion(
            isA<Result<Object?, AppFailure>>().having(
              (r) => r.errorOrNull,
              'failure',
              isA<AppFailure>()
                  .having((e) => e.code, 'code', entry.key)
                  .having((e) => e.isRetryable, 'recoverable', entry.value),
            ),
          ),
        );
      });
    }

    test('no_credentials maps to the port\'s invalid_credentials', () async {
      invoke.responses['refreshToken'] = {
        'error': {'code': 'no_credentials', 'message': 'no current user'},
      };

      await expectLater(
        channel.call('refreshToken', const {}),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>().having(
              (e) => e.code,
              'code',
              'invalid_credentials',
            ),
          ),
        ),
      );
    });

    test('an unknown code is preserved verbatim as non-recoverable', () async {
      invoke.responses['signInWithApple'] = {
        'error': {'code': 'web-context-cancelled', 'message': 'plugin code'},
      };

      await expectLater(
        channel.call('signInWithApple', const {}),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>()
                .having((e) => e.code, 'code', 'web-context-cancelled')
                .having((e) => e.isRetryable, 'recoverable', isFalse),
          ),
        ),
      );
    });
  });

  group('event stream typing (FR-008)', () {
    test(
      'payload events decode; error payloads surface as stream errors',
      () async {
        final received = <Object?>[];
        Object? error;
        final sub = channel
            .events('credentialChanges', const {})
            .listen(received.add, onError: (Object e) => error = e);

        listen
          ..emit({'uid': 'anon-1', 'idToken': 'id-1'})
          ..emit(null)
          ..emit({
            'error': {'code': 'network_request_failed', 'message': 'offline'},
          });
        await _pump();

        expect(received, [
          {'uid': 'anon-1', 'idToken': 'id-1'},
          null,
        ]);
        expect(
          error,
          isA<AppFailure>()
              .having((e) => e.code, 'code', 'network_request_failed')
              .having((e) => e.isRetryable, 'recoverable', isTrue),
        );
        await sub.cancel();
      },
    );

    test('a raw thrown error is wrapped as typed channel_error', () async {
      Object? error;
      final sub = channel
          .events('credentialChanges', const {})
          .listen((_) {}, onError: (Object e) => error = e);

      listen.emitError(StateError('stream died'));
      await _pump();

      expect(
        error,
        isA<AppFailure>()
            .having((e) => e.code, 'code', 'channel_error')
            .having((e) => e.isRetryable, 'recoverable', isFalse),
      );
      await sub.cancel();
    });
  });

  group('plugin-error code mapping', () {
    test('firebase network and rate-limit codes normalize to the taxonomy', () {
      expect(
        FirebasePluginsGateway.protocolCode(
          _fbException('network-request-failed'),
        ),
        'network_request_failed',
      );
      expect(
        FirebasePluginsGateway.protocolCode(_fbException('too-many-requests')),
        'too_many_requests',
      );
    });

    test('plugin cancellations normalize to user_cancelled', () {
      expect(
        FirebasePluginsGateway.protocolCode(_fbException('user-cancelled')),
        'user_cancelled',
      );
      expect(
        FirebasePluginsGateway.protocolCode(
          const SignInWithAppleAuthorizationException(
            code: AuthorizationErrorCode.canceled,
            message: 'cancelled',
          ),
        ),
        'user_cancelled',
      );
      expect(
        FirebasePluginsGateway.protocolCode(
          GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
        ),
        'user_cancelled',
      );
    });

    test('unknown plugin codes are preserved verbatim', () {
      expect(
        FirebasePluginsGateway.protocolCode(
          _fbException('account-exists-with-different-credential'),
        ),
        'account-exists-with-different-credential',
      );
      expect(
        FirebasePluginsGateway.protocolCode(StateError('not a plugin error')),
        'provider_error',
      );
    });
  });

  group('composition root (FR-008)', () {
    test('the three method instances share one gateway', () {
      final providers = [
        FirebaseAuthProvider(gateway: channel),
        FirebaseAuthProvider(
          gateway: channel,
          method: FirebaseSignInMethod.google,
        ),
        FirebaseAuthProvider(
          gateway: channel,
          method: FirebaseSignInMethod.apple,
        ),
      ];
      expect(providers.map((p) => p.id), [
        'firebase-anonymous',
        'firebase-google',
        'firebase-apple',
      ]);
      expect(providers.map((p) => p.kind), [
        AuthProviderKind.anonymous,
        AuthProviderKind.oauth,
        AuthProviderKind.oauth,
      ]);
      final ports = providers.cast<AuthProvider>();
      expect(
        ports.every((p) => p is CredentialStreamProvider),
        isTrue,
        reason: 'the exchange flow consumes the stream from any instance',
      );
    });
  });
}

// ── helpers ──────────────────────────────────────────────────────────────────

fb.FirebaseAuthException _fbException(String code) =>
    fb.FirebaseAuthException(code: code, message: 'taxonomy probe');

Future<void> _pump() => Future<void>.delayed(Duration.zero);

// ── scripted seams ───────────────────────────────────────────────────────────

class _ScriptedInvoke {
  final responses = <String, Map<String, Object?>>{};
  final errors = <String, Object>{};
  final Set<String> hang;

  _ScriptedInvoke({this.hang = const {}});

  Future<Map<String, Object?>?> call(
    String method,
    Map<String, Object?> args,
  ) async {
    if (hang.contains(method)) {
      await Completer<Map<String, Object?>?>().future;
    }
    final error = errors[method];
    if (error != null) throw error;
    return responses[method];
  }
}

class _ScriptedListen {
  final _events = StreamController<Object?>.broadcast();

  void emit(Object? event) => _events.add(event);

  void emitError(Object error) => _events.addError(error);

  Stream<Object?> events(String method, Map<String, Object?> args) =>
      _events.stream;
}
