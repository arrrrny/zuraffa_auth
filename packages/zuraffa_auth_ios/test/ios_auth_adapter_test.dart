import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_ios/src/ios_auth_channel.dart';
import 'package:zuraffa_auth_ios/src/ios_auth_context.dart';
import 'package:zuraffa_auth_ios/src/ios_credential_auth_provider.dart';
import 'package:zuraffa_auth_ios/src/ios_keychain_policy.dart';
import 'package:zuraffa_auth_ios/src/ios_keychain_session_store.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// The scripted channel: records calls, replays a scenario
/// (responses / errors / latencies) — the fake transport standing in for
/// the native embedder.
class _ScriptedChannel {
  final Duration latency;
  final FutureOr<Object?> Function(String method, Map<String, Object?> args)?
  handler;
  final calls = <String>[];
  final argsLog = <Map<String, Object?>>[];

  _ScriptedChannel({this.handler, this.latency = Duration.zero});

  Future<Object?> invoke(String method, Map<String, Object?> args) async {
    calls.add(method);
    argsLog.add(args);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return handler!(method, args);
  }
}

SessionSnapshot _session(String id) => SessionSnapshot(
  metadata: SessionMeta(
    id: id,
    type: 'auth',
    origin: 'https://example.com',
    profileId: 'default',
    createdAt: 1,
    updatedAt: 2,
  ),
  cookies: const [],
  partitions: const [],
  credentials: const {},
);

final _ctx = ZfaContext.root();

Map<String, Object?> _authorizationPayload() => {
  'accessToken': 'ios-access-1',
  'refreshToken': 'ios-refresh-1',
  'tokenType': 'Bearer',
  'expiresAt': 1_800_000,
  'scope': null,
  'subject': 'ios-user-1.appleid',
  'displayName': 'iOS User',
  'email': 'user@privaterelay.appleid.com',
};

const _context = IosAuthContext(bundleId: 'com.example.app', teamId: 'T34M');

IosCredentialAuthProvider _provider(_ScriptedChannel scripted) =>
    IosCredentialAuthProvider(
      channel: IosAuthChannel(invoke: scripted.invoke),
      context: _context,
    );

void main() {
  group('U1: channel envelope decodes success payloads (FR-001)', () {
    test('a success payload passes through as the returned map', () async {
      final scripted = _ScriptedChannel(handler: (m, a) => {'ok': true});
      final channel = IosAuthChannel(invoke: scripted.invoke);
      expect((await channel.call('ping', {})).valueOrNull, {'ok': true});
      expect(scripted.calls, ['ping']);
    });

    test(
      'a native error payload surfaces as a typed IosAuthException',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => {
            'error': {'code': 'weird_native', 'message': 'boom'},
          },
        );
        final channel = IosAuthChannel(invoke: scripted.invoke);
        await expectLater(
          channel.call('ping', {}),
          completion(
            isA<Result<Object?, AppFailure>>().having(
              (r) => r.errorOrNull,
              'failure',
              isA<AppFailure>()
                  .having((e) => e.code, 'code', 'weird_native')
                  .having((e) => e.message, 'message', 'boom'),
            ),
          ),
        );
      },
    );
  });

  group('U2: error taxonomy (FR-002)', () {
    Future<Object?> run(
      FutureOr<Object?> Function(String, Map<String, Object?>) handler,
    ) {
      final channel = IosAuthChannel(invoke: handler);
      return channel.call('authorize', {});
    }

    test(
      'no_credentials maps to the typed invalid-credentials error',
      () async {
        await expectLater(
          run(
            (m, a) => {
              'error': {'code': 'no_credentials', 'message': 'none'},
            },
          ),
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
      },
    );

    test(
      'user_cancelled and biometry_lockout map to Cancelled/PolicyDenied',
      () async {
        for (final code in ['user_cancelled', 'biometry_lockout']) {
          await expectLater(
            run(
              (m, a) => {
                'error': {'code': code, 'message': 'x'},
              },
            ),
            completion(
              isA<Result<Object?, AppFailure>>().having(
                (r) => r.errorOrNull,
                'failure',
                code == 'user_cancelled'
                    ? isA<CancelledFailure>()
                    : isA<PolicyDeniedFailure>(),
              ),
            ),
          );
        }
      },
    );

    test('keychain_unavailable is non-recoverable', () async {
      await expectLater(
        run(
          (m, a) => {
            'error': {'code': 'keychain_unavailable', 'message': 'x'},
          },
        ),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>().having(
              (e) => e.isRetryable,
              'recoverable',
              isFalse,
            ),
          ),
        ),
      );
    });

    test('unknown codes are preserved verbatim and non-recoverable', () async {
      await expectLater(
        run(
          (m, a) => {
            'error': {'code': 'totally_new_code', 'message': 'x'},
          },
        ),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>()
                .having((e) => e.code, 'code', 'totally_new_code')
                .having((e) => e.isRetryable, 'recoverable', isFalse),
          ),
        ),
      );
    });

    test(
      'a thrown non-typed failure becomes channel_error, non-recoverable',
      () async {
        await expectLater(
          run((m, a) => throw StateError('transport exploded')),
          completion(
            isA<Result<Object?, AppFailure>>().having(
              (r) => r.errorOrNull,
              'failure',
              isA<AppFailure>()
                  .having((e) => e.code, 'code', 'channel_error')
                  .having((e) => e.isRetryable, 'recoverable', isFalse),
            ),
          ),
        );
      },
    );
  });

  group('U3: timeout policy (FR-003)', () {
    test(
      'a call past the configured window surfaces recoverable timeout',
      () async {
        final scripted = _ScriptedChannel(
          latency: const Duration(milliseconds: 80),
          handler: (m, a) => <String, Object?>{'ok': true},
        );
        final channel = IosAuthChannel(
          invoke: scripted.invoke,
          timeout: const Duration(milliseconds: 10),
        );
        await expectLater(
          channel.call('authorize', {}),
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

    test('the default window is 30 seconds', () {
      expect(
        IosAuthChannel(invoke: (_, _) async => null).timeout,
        const Duration(seconds: 30),
      );
    });
  });

  group('U4: signIn maps the authorization payload (FR-004)', () {
    test(
      'the typed AuthResult carries the mapped token, subject and email',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => _authorizationPayload(),
        );
        final result = await _provider(scripted)
            .signIn(
              const AuthCredentials(
                identifier: 'user@example.com',
                secret: 'pw',
              ),
              _ctx,
            )
            .then((r) => r.valueOrNull!);
        expect(result.token.accessToken, 'ios-access-1');
        expect(result.token.refreshToken, 'ios-refresh-1');
        expect(result.subject, 'ios-user-1.appleid');
        expect(result.email, 'user@privaterelay.appleid.com');
        expect(scripted.calls, ['authorize']);
      },
    );

    test(
      'every request carries the identifier and the context metadata',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => _authorizationPayload(),
        );
        await _provider(scripted).signIn(
          const AuthCredentials(identifier: 'user@example.com', secret: 'pw'),
          _ctx,
        );
        expect(scripted.argsLog.single['identifier'], 'user@example.com');
        expect(scripted.argsLog.single['bundleId'], 'com.example.app');
        expect(scripted.argsLog.single['teamId'], 'T34M');
      },
    );
  });

  group('U5: refresh maps a fresh token (FR-005)', () {
    test('refreshCredential maps the payload into AuthToken', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => {
          'accessToken': 'ios-access-2',
          'refreshToken': 'ios-refresh-2',
          'tokenType': 'Bearer',
          'expiresAt': 1_900_000,
          'scope': null,
        },
      );
      final fresh = await _provider(scripted)
          .refresh(
            AuthToken.fromTrusted(
              accessToken: 'ios-access-1',
              refreshToken: 'ios-refresh-1',
              tokenType: 'Bearer',
              expiresAt: 1_800_000,
              scope: null,
            ),
            _ctx,
          )
          .then((r) => r.valueOrNull!);
      expect(scripted.calls, ['refreshCredential']);
      expect(fresh.accessToken, 'ios-access-2');
      expect(fresh.expiresAt, 1_900_000);
    });
  });

  group('U6: signOut is best-effort (FR-006)', () {
    test('a channel failure on revoke is swallowed', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => {
          'error': {'code': 'revoke_unsupported', 'message': 'x'},
        },
      );
      await _provider(scripted).signOut(
        AuthToken.fromTrusted(
          accessToken: 'a',
          refreshToken: null,
          tokenType: 'Bearer',
          expiresAt: null,
          scope: null,
        ),
        _ctx,
      );
      expect(scripted.calls, ['revokeCredential']);
    });
  });

  group('U7: store persists the JSON envelope with the policy (FR-007)', () {
    test(
      'save writes under the service prefix with the policy; load round-trips',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) {
            if (m == 'secureWrite') return {'written': true};
            if (m == 'secureRead') {
              return {'value': jsonEncode(_session('s1').toSecureJson())};
            }
            throw StateError('unexpected $m');
          },
        );
        final store = IosKeychainSessionStore(
          channel: IosAuthChannel(invoke: scripted.invoke),
          policy: const IosKeychainPolicy.afterFirstUnlock(),
        );
        await store.save(_session('s1'), ctx: _ctx);
        final restored = await store.load('s1', ctx: _ctx);
        expect(restored!.metadata.id, 's1');
        expect(scripted.argsLog[0]['key'], 'zuraffa-auth.session.s1');
        expect(scripted.argsLog[0]['accessibility'], 'afterFirstUnlock');
        expect(scripted.argsLog[1]['key'], 'zuraffa-auth.session.s1');
      },
    );
  });

  group('U8: policy validation (FR-008)', () {
    test('the known policies declare their canonical values', () {
      expect(const IosKeychainPolicy.whenUnlocked().value, 'whenUnlocked');
      expect(
        const IosKeychainPolicy.afterFirstUnlock().value,
        'afterFirstUnlock',
      );
      expect(const IosKeychainPolicy.always().value, 'always');
    });

    test(
      'an unknown policy value surfaces typed invalid_policy at first write',
      () async {
        final scripted = _ScriptedChannel(handler: (m, a) => {'written': true});
        final store = IosKeychainSessionStore(
          channel: IosAuthChannel(invoke: scripted.invoke),
          policy: const IosKeychainPolicy.custom('forever'),
        );
        await expectLater(
          store.save(_session('s1'), ctx: _ctx),
          throwsA(
            isA<AppFailure>().having((e) => e.code, 'code', 'invalid_policy'),
          ),
        );
        expect(scripted.calls, isEmpty, reason: 'refused before the transport');
      },
    );
  });

  group('U9: SessionPort contract compliance (FR-009)', () {
    test(
      'a corrupted stored payload reads as signed-out, never throws',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => {'value': '{not-json'},
        );
        expect(
          await IosKeychainSessionStore(
            channel: IosAuthChannel(invoke: scripted.invoke),
          ).load('s1', ctx: _ctx),
          isNull,
        );
      },
    );

    test('list skips unreadable and foreign entries, keeps the rest', () async {
      final good = jsonEncode(_session('good').toSecureJson());
      final scripted = _ScriptedChannel(
        handler: (m, a) {
          if (m == 'secureKeys') {
            return {
              'keys': [
                'zuraffa-auth.session.good',
                'zuraffa-auth.session.bad',
                'other:foreign',
              ],
            };
          }
          if (m == 'secureRead') {
            return (a['key'] as String).endsWith('bad')
                ? {'value': 'nope{'}
                : {'value': good};
          }
          throw StateError('unexpected $m');
        },
      );
      final sessions = await IosKeychainSessionStore(
        channel: IosAuthChannel(invoke: scripted.invoke),
      ).listAll(ctx: _ctx);
      expect(sessions.single.metadata.id, 'good');
    });

    test('delete reports whether a session was removed', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => m == 'secureDelete' ? {'deleted': true} : null,
      );
      expect(
        await IosKeychainSessionStore(
          channel: IosAuthChannel(invoke: scripted.invoke),
        ).delete('s1', ctx: _ctx),
        isTrue,
      );
    });
  });

  group('U10: composition root (FR-010)', () {
    test('the adapter wires provider and store by constructor injection', () {
      final channel = IosAuthChannel(invoke: (_, _) async => null);
      final provider = IosCredentialAuthProvider(channel: channel);
      expect(provider.id, 'ios-authorization');
      expect(provider.kind, AuthProviderKind.biometric);
      expect(
        IosKeychainSessionStore(channel: channel),
        isA<SessionStorePort>(),
      );
    });

    test('composition honors the injected timeout end to end', () async {
      final scripted = _ScriptedChannel(
        latency: const Duration(milliseconds: 80),
        handler: (m, a) => <String, Object?>{'ok': true},
      );
      final provider = IosCredentialAuthProvider(
        channel: IosAuthChannel(
          invoke: scripted.invoke,
          timeout: const Duration(milliseconds: 10),
        ),
      );
      final result = await provider.signIn(
        const AuthCredentials(identifier: 'user@example.com', secret: 'pw'),
        _ctx,
      );
      expect(result.errorOrNull!.code, 'timeout');
      expect(result.errorOrNull!.isRetryable, isTrue);
    });
  });

  group('A1: the authorize → persist → restore journey (SC-003)', () {
    test(
      'end to end over the scripted channel through the real AuthService',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) {
            if (m == 'authorize') return _authorizationPayload();
            if (m == 'secureWrite') return {'written': true};
            if (m == 'secureRead') return null;
            throw StateError('unexpected $m');
          },
        );
        final channel = IosAuthChannel(invoke: scripted.invoke);
        final auth = AuthService(
          providers: [
            IosCredentialAuthProvider(channel: channel, context: _context),
          ],
          sessions: IosKeychainSessionStore(channel: channel),
        );
        final session = await auth
            .signIn(
              'ios-authorization',
              const AuthCredentials(
                identifier: 'user@example.com',
                secret: 'pw',
              ),
              _ctx,
            )
            .then((r) => r.valueOrNull!);
        expect(session.token.accessToken, 'ios-access-1');
        expect(session.identity.subject, 'ios-user-1.appleid');
        expect(scripted.calls, contains('secureWrite'));
      },
    );
  });

  group('A2: typed errors surface end to end (SC-003 journey)', () {
    test('a cancelled native flow reaches the app as a typed error', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => {
          'error': {'code': 'user_cancelled', 'message': 'cancelled'},
        },
      );
      final channel = IosAuthChannel(invoke: scripted.invoke);
      final auth = AuthService(
        providers: [
          IosCredentialAuthProvider(channel: channel, context: _context),
        ],
        sessions: IosKeychainSessionStore(channel: channel),
      );
      await expectLater(
        auth.signIn(
          'ios-authorization',
          const AuthCredentials(identifier: 'user@example.com', secret: 'pw'),
          _ctx,
        ),
        completion(
          isA<Result<Object?, AppFailure>>().having(
            (r) => r.errorOrNull,
            'failure',
            isA<AppFailure>()
                .having((e) => e.code, 'code', 'user_cancelled')
                .having((e) => e.isRetryable, 'recoverable', isFalse),
          ),
        ),
      );
    });
  });

  group('A3: the session survives a restart (SC-003 journey)', () {
    test('a fresh service over the same store restores the session', () async {
      final written = <String, String>{};
      final firstScripted = _ScriptedChannel(
        handler: (m, a) {
          if (m == 'authorize') return _authorizationPayload();
          if (m == 'secureWrite') {
            written[a['key'] as String] = a['value'] as String;
            return {'written': true};
          }
          throw StateError('unexpected $m');
        },
      );
      final firstChannel = IosAuthChannel(invoke: firstScripted.invoke);
      final first = AuthService(
        providers: [
          IosCredentialAuthProvider(channel: firstChannel, context: _context),
        ],
        sessions: IosKeychainSessionStore(channel: firstChannel),
      );
      await first.signIn(
        'ios-authorization',
        const AuthCredentials(identifier: 'user@example.com', secret: 'pw'),
        _ctx,
      );
      final restartScripted = _ScriptedChannel(
        handler: (m, a) {
          if (m == 'secureRead') {
            final value = written[a['key'] as String];
            return value == null ? null : {'value': value};
          }
          if (m == 'authorize') {
            return {
              'error': {'code': 'no_credentials', 'message': 'locked'},
            };
          }
          throw StateError('unexpected $m');
        },
      );
      final restartChannel = IosAuthChannel(invoke: restartScripted.invoke);
      final second = AuthService(
        providers: [
          IosCredentialAuthProvider(channel: restartChannel, context: _context),
        ],
        sessions: IosKeychainSessionStore(channel: restartChannel),
      );
      final restored = await second.restore(_ctx).then((r) => r.valueOrNull!);
      expect(restored.token.accessToken, 'ios-access-1');
    });
  });

  group('package hygiene', () {
    // The publish graph is asserted structurally against the workspace's own
    // pubspecs rather than literal version strings (#18): an intentional
    // dependency bump rewrites those files together, and this test only
    // requires the family to stay consistent.
    String constraintOf(String pubspecText, String pkg) {
      final match = RegExp(
        '^  $pkg: (\\^?\\S+)',
        multiLine: true,
      ).firstMatch(pubspecText);
      return match?.group(1) ?? '';
    }

    String versionOf(String pubspecText) {
      final match = RegExp(
        '^version: (\\S+)',
        multiLine: true,
      ).firstMatch(pubspecText);
      return match?.group(1) ?? '';
    }

    test('pubspec pins the expected publish graph', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final app = File('../zuraffa_auth/pubspec.yaml').readAsStringSync();
      final platform = File('../zuraffa_auth_platform_interface/pubspec.yaml')
          .readAsStringSync();
      // The federated siblings resolve through the root workspace; no
      // committed path override remains in the member pubspec.
      expect(pubspec.contains('dependency_overrides'), isFalse);
      // In-family constraints track the app and platform core versions.
      expect(constraintOf(pubspec, 'zuraffa_auth'), '^${versionOf(app)}');
      expect(
        constraintOf(pubspec, 'zuraffa_auth_platform_interface'),
        '^${versionOf(platform)}',
      );
      // Platform-core constraints ride along with the app package's own.
      expect(constraintOf(pubspec, 'zuraffa'), constraintOf(app, 'zuraffa'));
      expect(
        constraintOf(pubspec, 'zuraffa_session'),
        constraintOf(app, 'zuraffa_session'),
      );
    });
  });
}
