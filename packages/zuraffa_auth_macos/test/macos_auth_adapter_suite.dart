import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_macos/src/macos_auth_channel.dart';
import 'package:zuraffa_auth_macos/src/macos_auth_context.dart';
import 'package:zuraffa_auth_macos/src/macos_credential_auth_provider.dart';
import 'package:zuraffa_auth_macos/src/macos_keychain_session_store.dart';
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

SessionSnapshot _session(String id) => SessionSnapshot.fromTrusted(
  metadata: SessionMeta.fromTrusted(
    id: id,
    type: 'auth',
    origin: 'https://example.com',
    profileId: 'default',
    createdAt: 1,
    updatedAt: 2,
  ),
  cookies: const <CookieRecord>[],
  partitions: const <StoragePartition>[],
  credentials: const <String, String>{},
);

final _ctx = ZfaContext.root();

Map<String, Object?> _authorizationPayload() => {
  'accessToken': 'macos-access-1',
  'refreshToken': 'macos-refresh-1',
  'tokenType': 'Bearer',
  'expiresAt': 1_800_000,
  'scope': null,
  'subject': 'macos-user-1',
  'displayName': 'macOS User',
  'email': 'user@example.com',
};

const _context = MacosAuthContext(bundleId: 'com.example.app', teamId: 'T34M');

MacosCredentialAuthProvider _provider(_ScriptedChannel scripted) =>
    MacosCredentialAuthProvider(
      channel: MacosAuthChannel(invoke: scripted.invoke),
      context: _context,
    );

MacosKeychainSessionStore _store(
  _ScriptedChannel scripted, {
  bool dataProtection = true,
}) => MacosKeychainSessionStore(
  channel: MacosAuthChannel(invoke: scripted.invoke),
  context: _context,
  dataProtection: dataProtection,
);

void adapterGroups() {
  group('U1: channel envelope decodes success payloads (FR-001)', () {
    test('a success payload passes through as the returned map', () async {
      final scripted = _ScriptedChannel(handler: (m, a) => {'ok': true});
      final channel = MacosAuthChannel(invoke: scripted.invoke);
      expect((await channel.call('ping', {})).valueOrNull, {'ok': true});
      expect(scripted.calls, ['ping']);
    });

    test(
      'a native error payload surfaces as a typed MacosAuthException',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => {
            'error': {'code': 'weird_native', 'message': 'boom'},
          },
        );
        final channel = MacosAuthChannel(invoke: scripted.invoke);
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
      final channel = MacosAuthChannel(invoke: handler);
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
      'user_cancelled and interaction_not_allowed map to Cancelled/PolicyDenied',
      () async {
        for (final code in ['user_cancelled', 'interaction_not_allowed']) {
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

    test(
      'keychain_unavailable and entitlement_missing are non-recoverable',
      () async {
        for (final code in ['keychain_unavailable', 'entitlement_missing']) {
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
                isA<AppFailure>().having(
                  (e) => e.isRetryable,
                  'recoverable($code)',
                  isFalse,
                ),
              ),
            ),
          );
        }
      },
    );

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
        final channel = MacosAuthChannel(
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
        MacosAuthChannel(invoke: (_, _) async => null).timeout,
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
        expect(result.token.accessToken, 'macos-access-1');
        expect(result.subject, 'macos-user-1');
        expect(result.displayName, 'macOS User');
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
        expect(
          scripted.argsLog.single['dataProtection'],
          isTrue,
          reason: 'FR-008: every provider request carries the flavor flag',
        );
      },
    );
  });

  group('U5: refresh maps a fresh token (FR-005)', () {
    test('refreshCredential maps the payload into AuthToken', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => {
          'accessToken': 'macos-access-2',
          'refreshToken': 'macos-refresh-2',
          'tokenType': 'Bearer',
          'expiresAt': 1_900_000,
          'scope': null,
        },
      );
      final fresh = await _provider(scripted)
          .refresh(
            AuthToken.fromTrusted(
              accessToken: 'macos-access-1',
              refreshToken: 'macos-refresh-1',
              tokenType: 'Bearer',
              expiresAt: 1_800_000,
              scope: null,
            ),
            _ctx,
          )
          .then((r) => r.valueOrNull!);
      expect(scripted.calls, ['refreshCredential']);
      expect(fresh.accessToken, 'macos-access-2');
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

  group('U9: SessionPort contract compliance (FR-009)', () {
    test(
      'a corrupted stored payload is a typed corrupt failure, never a throw',
      () async {
        final scripted = _ScriptedChannel(
          handler: (m, a) => {'value': '{not-json'},
        );
        final loaded = await _store(scripted).load('s1', _ctx);
        expect(loaded.errorOrNull?.code, 'session.corrupt');
      },
    );

    test('list skips unreadable and foreign entries, keeps the rest', () async {
      final good = jsonEncode(_session('good').toWire());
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
      final sessions = (await _store(scripted).listAll(_ctx)).valueOrNull!;
      expect(sessions.single.metadata.id, 'good');
    });

    test('delete reports whether a session was removed', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) => m == 'secureDelete' ? {'deleted': true} : null,
      );
      expect((await _store(scripted).delete('s1', _ctx)).valueOrNull, isTrue);
    });
  });

  group('U10: composition root (FR-010)', () {
    test('the adapter wires provider and store by constructor injection', () {
      final channel = MacosAuthChannel(invoke: (_, _) async => null);
      final provider = MacosCredentialAuthProvider(channel: channel);
      expect(provider.id, 'macos-authorization');
      expect(provider.kind, AuthProviderKind.biometric);
      expect(
        MacosKeychainSessionStore(channel: channel),
        isA<SessionStorePort>(),
      );
    });

    test('composition honors the injected timeout end to end', () async {
      final scripted = _ScriptedChannel(
        latency: const Duration(milliseconds: 80),
        handler: (m, a) => <String, Object?>{'ok': true},
      );
      final provider = MacosCredentialAuthProvider(
        channel: MacosAuthChannel(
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
        final channel = MacosAuthChannel(invoke: scripted.invoke);
        final auth = AuthService(
          providers: [
            MacosCredentialAuthProvider(channel: channel, context: _context),
          ],
          sessions: MacosKeychainSessionStore(
            channel: channel,
            context: _context,
          ),
        );
        final session = await auth
            .signIn(
              'macos-authorization',
              const AuthCredentials(
                identifier: 'user@example.com',
                secret: 'pw',
              ),
              _ctx,
            )
            .then((r) => r.valueOrNull!);
        expect(session.token.accessToken, 'macos-access-1');
        expect(session.identity.subject, 'macos-user-1');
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
      final channel = MacosAuthChannel(invoke: scripted.invoke);
      final auth = AuthService(
        providers: [
          MacosCredentialAuthProvider(channel: channel, context: _context),
        ],
        sessions: MacosKeychainSessionStore(
          channel: channel,
          context: _context,
        ),
      );
      await expectLater(
        auth.signIn(
          'macos-authorization',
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
      final firstChannel = MacosAuthChannel(invoke: firstScripted.invoke);
      final first = AuthService(
        providers: [
          MacosCredentialAuthProvider(channel: firstChannel, context: _context),
        ],
        sessions: MacosKeychainSessionStore(
          channel: firstChannel,
          context: _context,
        ),
      );
      await first.signIn(
        'macos-authorization',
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
      final restartChannel = MacosAuthChannel(invoke: restartScripted.invoke);
      final second = AuthService(
        providers: [
          MacosCredentialAuthProvider(
            channel: restartChannel,
            context: _context,
          ),
        ],
        sessions: MacosKeychainSessionStore(
          channel: restartChannel,
          context: _context,
        ),
      );
      final restored = await second.restore(_ctx).then((r) => r.valueOrNull!);
      expect(restored.token.accessToken, 'macos-access-1');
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

    test('pubspec joins the workspace publish graph', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final root = File('../../pubspec.yaml').readAsStringSync();
      final app = File('../zuraffa_auth/pubspec.yaml').readAsStringSync();
      final platform = File(
        '../zuraffa_auth_platform_interface/pubspec.yaml',
      ).readAsStringSync();
      // The family resolves through the one workspace, never committed path
      // overrides (the canonical `zfa plugin` layout).
      expect(pubspec.contains('resolution: workspace'), isTrue);
      expect(pubspec.contains('dependency_overrides'), isFalse);
      expect(root.contains('packages/zuraffa_auth_macos'), isTrue);
      // In-family constraints track the app and platform core versions.
      expect(constraintOf(pubspec, 'zuraffa_auth'), '^${versionOf(app)}');
      expect(
        constraintOf(pubspec, 'zuraffa_auth_platform_interface'),
        '^${versionOf(platform)}',
      );
    });
  });
}

void storeGroups() {
  group('U7: store persists the JSON envelope (FR-007)', () {
    test('save writes under the service prefix; load round-trips', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) {
          if (m == 'secureWrite') return {'written': true};
          if (m == 'secureRead') {
            return {'value': jsonEncode(_session('s1').toWire())};
          }
          throw StateError('unexpected $m');
        },
      );
      final store = _store(scripted);
      await store.save(_session('s1'), _ctx);
      final restored = (await store.load('s1', _ctx)).valueOrNull;
      expect(restored!.metadata.id, 's1');
      expect(restored.metadata.type, 'auth');
      expect(scripted.argsLog[0]['key'], 'zuraffa-auth.session.s1');
      expect(scripted.argsLog[1]['key'], 'zuraffa-auth.session.s1');
    });
  });

  group('U8: declared keychain flavor (FR-008)', () {
    test('every store call carries the dataProtection flag', () async {
      final scripted = _ScriptedChannel(
        handler: (m, a) {
          if (m == 'secureWrite') return {'written': true};
          if (m == 'secureRead') return null;
          throw StateError('unexpected $m');
        },
      );
      final store = _store(scripted, dataProtection: true);
      await store.save(_session('s1'), _ctx);
      await store.load('s1', _ctx);
      expect(scripted.argsLog[0]['dataProtection'], isTrue);
      expect(scripted.argsLog[1]['dataProtection'], isTrue);
    });

    test('writes carry the bundleId partition owner', () async {
      final scripted = _ScriptedChannel(handler: (m, a) => {'written': true});
      await _store(scripted).save(_session('s1'), _ctx);
      expect(scripted.argsLog.single['partitions'], ['com.example.app']);
    });

    test('the legacy flavor travels as dataProtection: false', () async {
      final scripted = _ScriptedChannel(handler: (m, a) => {'written': true});
      await _store(scripted, dataProtection: false).save(_session('s1'), _ctx);
      expect(scripted.argsLog.single['dataProtection'], isFalse);
    });
  });
}
