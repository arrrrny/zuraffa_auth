// Headless deterministic verification suite for all REQ-01..REQ-11
// requirements in EXAMPLE_PLAN.md. Zero live credentials, network, Firebase
// projects, or Keychain prompts are used.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart' as core_auth;
import 'package:zuraffa_auth_android/zuraffa_auth_android.dart';
import 'package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart' as fb_auth;
import 'package:zuraffa_auth_ios/zuraffa_auth_ios.dart';
import 'package:zuraffa_auth_macos/zuraffa_auth_macos.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

class _FakeAuthProvider implements core_auth.AuthProvider {
  _FakeAuthProvider({
    this.id = 'demo',
    this.kind = core_auth.AuthProviderKind.password,
    this.failSignOut = false,
  });

  @override
  final String id;

  @override
  final core_auth.AuthProviderKind kind;

  final bool failSignOut;
  int _counter = 0;

  @override
  Future<Result<core_auth.AuthResult, AppFailure>> signIn(
    core_auth.AuthCredentials credentials,
    ZfaContext context,
  ) async {
    if (credentials.secret != 'password') {
      return Err(core_auth.AuthFailures.invalidCredentials(id));
    }
    _counter++;
    return Ok(
      core_auth.AuthResult(
        token: core_auth.AuthToken.fromTrusted(
          accessToken: 'access-$_counter',
          refreshToken: credentials.extras['noRefresh'] == 'true'
              ? null
              : 'refresh-$_counter',
          tokenType: 'Bearer',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
        ),
        subject: credentials.identifier,
        displayName: 'Ada Lovelace',
        email: credentials.identifier.contains('@')
            ? credentials.identifier
            : null,
      ),
    );
  }

  @override
  Future<Result<core_auth.AuthToken, AppFailure>> refresh(
    core_auth.AuthToken token,
    ZfaContext context,
  ) async {
    if (token.refreshToken == null) {
      return Err(core_auth.AuthFailures.refreshFailed(id));
    }
    _counter++;
    return Ok(
      core_auth.AuthToken.fromTrusted(
        accessToken: 'access-$_counter',
        refreshToken: 'refresh-$_counter',
        tokenType: 'Bearer',
        expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    core_auth.AuthToken token,
    ZfaContext context,
  ) async {
    if (failSignOut) {
      return Err(
        AppFailure.network(message: 'remote revoke failed', code: 'net_err'),
      );
    }
    return const Ok<void, AppFailure>(null);
  }
}

class _FakeFirebaseGateway implements core_auth.FirebaseAuthGateway {
  final eventsController = StreamController<Object?>.broadcast();
  final calls = <String>[];
  core_auth.FirebaseAuthException? nextError;

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    calls.add(method);
    final err = nextError;
    if (err != null) {
      nextError = null;
      return Err(err.toFailure());
    }
    return switch (method) {
      'signInAnonymously' => const Ok({
        'uid': 'anon-1',
        'idToken': 'anon-token',
      }),
      'signInWithGoogle' => const Ok({
        'uid': 'google-1',
        'idToken': 'google-token',
        'email': 'ada@google.dev',
        'displayName': 'Ada Google',
      }),
      'signInWithApple' => const Ok({
        'uid': 'apple-1',
        'idToken': 'apple-token',
        'email': 'ada@apple.dev',
      }),
      'refreshToken' => const Ok({
        'idToken': 'refreshed-token',
        'refreshToken': 'refreshed-r',
      }),
      'signOut' => const Ok({'signedOut': true}),
      _ => Err(
        core_auth.FirebaseAuthException('unknown_method', method).toFailure(),
      ),
    };
  }

  @override
  Stream<Object?> events(String method, Map<String, Object?> args) =>
      eventsController.stream;
}

final class _FakePlatformPort implements AuthPlatformPort {
  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    if (method == 'verifyToken') {
      final token = args['token'];
      if (token == 'ok') return const Ok({'valid': true});
      if (token == 'malformed') return const Ok({'valid': 'not-bool'});
      return const Ok({'valid': false});
    }
    return Ok({'echo': method});
  }

  @override
  Future<void> dispose() async {}
}

class _TempFileSessionStore implements core_auth.SessionStorePort {
  _TempFileSessionStore(this.dir);
  final Directory dir;

  File _file(String id) => File('${dir.path}/$id.json');

  @override
  Future<Result<void, AppFailure>> save(
    core_auth.SessionSnapshot snapshot,
    ZfaContext context,
  ) async {
    await dir.create(recursive: true);
    await _file(snapshot.metadata.id)
        .writeAsString(jsonEncode(snapshot.toWire()));
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<core_auth.SessionSnapshot?, AppFailure>> load(
    String id,
    ZfaContext context,
  ) async {
    final file = _file(id);
    if (!await file.exists()) {
      return const Ok<core_auth.SessionSnapshot?, AppFailure>(null);
    }
    final raw = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    return core_auth.SessionSnapshot.fromWire(raw).fold(
      (value) => Ok<core_auth.SessionSnapshot?, AppFailure>(value),
      (_) => Err(core_auth.SessionFailures.corrupt(id)),
    );
  }

  @override
  Future<Result<bool, AppFailure>> delete(String id, ZfaContext context) async {
    final file = _file(id);
    if (!await file.exists()) return const Ok(false);
    await file.delete();
    return const Ok(true);
  }

  @override
  Future<Result<List<core_auth.SessionSnapshot>, AppFailure>> listAll(
    ZfaContext context,
  ) async => const Ok(<core_auth.SessionSnapshot>[]);
}

core_auth.SessionSnapshot _snapshot(String id) =>
    core_auth.SessionSnapshot.fromTrusted(
      metadata: core_auth.SessionMeta.fromTrusted(
        id: id,
        type: 'auth',
        origin: 'zuraffa://auth',
        profileId: 'test',
        createdAt: 1000,
        updatedAt: 1000,
      ),
      cookies: const <core_auth.CookieRecord>[],
      partitions: const <core_auth.StoragePartition>[],
      credentials: const <String, String>{},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final passed = <String>[];

  void recordPass(String req, String title) {
    final line = '[PASS] $req: $title';
    passed.add(line);
    // ignore: avoid_print
    print(line);
  }

  tearDownAll(() {
    expect(passed.length, 11);
    // ignore: avoid_print
    print('ALL CHECKS PASSED');
  });

  test('REQ-01: Domain Entities & Zorphy Archetype Contracts', () {
    expect(core_auth.AuthProviderKind.values.length, 5);
    expect(
      core_auth.AuthProviderKind.values.toSet().length,
      core_auth.AuthProviderKind.values.length,
    );

    const identity = core_auth.AuthIdentity.fromTrusted(
      id: 'demo',
      provider: core_auth.AuthProviderKind.password,
      displayName: 'Ada',
      email: 'ada@example.dev',
      subject: 'user-1',
    );
    final identityRoundTrip = core_auth.AuthIdentity.fromWire(identity.toWire())
        .getOrThrow();
    expect(identityRoundTrip, identity);
    expect(identity.copyWith(email: null).email, isNull);
    expect(core_auth.AuthIdentityFields.all, isNotEmpty);
    expect(
      core_auth.AuthIdentity.lenses.email.get(identity),
      'ada@example.dev',
    );
    expect(core_auth.AuthIdentityMockData.single(seed: 1).id, isNotEmpty);

    const token = core_auth.AuthToken.fromTrusted(
      accessToken: 'acc-1',
      refreshToken: 'ref-1',
      tokenType: 'Bearer',
      expiresAt: 123456,
      scope: 'read',
    );
    final tokenRoundTrip = core_auth.AuthToken.fromWire(token.toWire())
        .getOrThrow();
    expect(tokenRoundTrip, token);
    final clearedToken = token.copyWith(
      refreshToken: null,
      expiresAt: null,
      scope: null,
    );
    expect(clearedToken.refreshToken, isNull);
    expect(clearedToken.expiresAt, isNull);
    expect(clearedToken.scope, isNull);
    expect(core_auth.AuthTokenFields.all, isNotEmpty);
    expect(core_auth.AuthTokenMockData.list(count: 2).length, 2);

    final session = core_auth.AuthSession.fromTrusted(
      id: 'sess-1',
      identity: identity,
      token: token,
      createdAt: 10,
      updatedAt: 20,
    );
    final sessionRoundTrip = core_auth.AuthSession.fromWire(session.toWire())
        .getOrThrow();
    expect(sessionRoundTrip, session);
    final patch = core_auth.AuthSessionPatch().withUpdatedAt(30);
    expect(patch.apply(session).updatedAt, 30);
    expect(core_auth.AuthSessionWireFixtures.corruptMaps(), isNotEmpty);
    for (final corrupt in core_auth.AuthSessionWireFixtures.corruptMaps()) {
      expect(
        core_auth.AuthSession.fromWire(corrupt).fold((_) => false, (_) => true),
        isTrue,
      );
    }
    expect(
      core_auth.AuthToken.fromWire(<String, Object?>{
        'accessToken': 42,
        'tokenType': 'Bearer',
        'expiresAt': 'not-an-int',
      }).fold((_) => false, (_) => true),
      isTrue,
    );
    expect(core_auth.AuthSessionFields.all, isNotEmpty);
    expect(core_auth.AuthSessionMockData.single(seed: 3).id, isNotEmpty);

    const creds = core_auth.AuthCredentials(
      identifier: 'ada@example.dev',
      secret: 'pw',
    );
    const result = core_auth.AuthResult(
      token: token,
      subject: 'user-1',
      displayName: 'Ada',
      email: 'ada@example.dev',
    );
    expect(creds.identifier, 'ada@example.dev');
    expect(result.subject, 'user-1');

    recordPass('REQ-01', 'Domain Entities & Zorphy Archetype Contracts');
  });

  test('REQ-02: Core Auth Service, Provider Port & Typed Failures', () async {
    final tmp = await Directory.systemTemp.createTemp('zuraffa_auth_req02_');
    addTearDown(() => tmp.delete(recursive: true));
    final ctx = ZfaContext.root();
    final store = _TempFileSessionStore(tmp);
    final provider = _FakeAuthProvider();
    final service = core_auth.AuthService(
      providers: [provider],
      sessions: store,
    );

    expect(
      (await service.signIn(
        'missing',
        const core_auth.AuthCredentials(identifier: 'a', secret: 'b'),
        ctx,
      )).errorOrNull?.code,
      'unknown_provider',
    );
    expect(
      (await service.signIn(
        'demo',
        const core_auth.AuthCredentials(identifier: 'a', secret: 'bad'),
        ctx,
      )).errorOrNull?.code,
      'invalid_credentials',
    );
    expect((await service.refreshNow(ctx)).errorOrNull?.code, 'not_signed_in');

    final signedIn = await service.signIn(
      'demo',
      const core_auth.AuthCredentials(
        identifier: 'ada@example.dev',
        secret: 'password',
      ),
      ctx,
    );
    expect(signedIn.isOk, isTrue);

    final restarted = core_auth.AuthService(
      providers: [provider],
      sessions: store,
    );
    final restored = await restarted.restore(ctx);
    expect(
      restored.valueOrNull?.token.accessToken,
      signedIn.valueOrNull?.token.accessToken,
    );

    final refreshed = await restarted.refreshNow(ctx);
    expect(refreshed.isOk, isTrue);
    expect(
      refreshed.valueOrNull?.token.accessToken,
      isNot(signedIn.valueOrNull?.token.accessToken),
    );
    expect(
      (await restarted.currentSession(context: ctx))
          .valueOrNull
          ?.token
          .accessToken,
      refreshed.valueOrNull?.token.accessToken,
    );

    // Refresh failure when refresh token is absent.
    await restarted.signIn(
      'demo',
      const core_auth.AuthCredentials(
        identifier: 'ada@example.dev',
        secret: 'password',
        extras: {'noRefresh': 'true'},
      ),
      ctx,
    );
    expect(
      (await restarted.refreshNow(ctx)).errorOrNull?.code,
      'refresh_failed',
    );

    // signOut clears stored session even if remote revocation returns Err.
    final failingRevoke = core_auth.AuthService(
      providers: [_FakeAuthProvider(failSignOut: true)],
      sessions: store,
    );
    expect((await failingRevoke.signOut(ctx)).isOk, isTrue);
    expect((await failingRevoke.restore(ctx)).valueOrNull, isNull);

    recordPass('REQ-02', 'Core Auth Service, Provider Port & Typed Failures');
  });

  test('REQ-03: AuthModule Composition & zuraffa_session Re-exports', () async {
    final ctx = ZfaContext.root();
    final registry = ZfaPlatformPortRegistry<AuthPlatformPort>(
      UnimplementedAuthPlatform.new,
    );
    registry.register(_FakePlatformPort());
    final module = core_auth.AuthModule(
      providers: [_FakeAuthProvider()],
      sessions: core_auth.InMemorySessionStore(),
      platform: registry,
    );
    expect(module.id, 'zuraffa_auth');
    expect(module.service, isNull);
    expect((await module.start(ctx)).isOk, isTrue);
    final firstService = module.service;
    expect(firstService, isNotNull);
    // Idempotent second start keeps the same service instance.
    expect((await module.start(ctx)).isOk, isTrue);
    expect(identical(module.service, firstService), isTrue);

    final signedIn = await firstService!.signIn(
      'demo',
      const core_auth.AuthCredentials(identifier: 'ada', secret: 'password'),
      ctx,
    );
    expect(signedIn.isOk, isTrue);
    expect((await firstService.restore(ctx)).valueOrNull, isNotNull);

    await module.stop();
    expect(module.service, isNull);
    await module.stop(); // idempotent

    // Re-exported zuraffa_session compat symbols are reachable directly.
    final snap = _snapshot('compat-1');
    expect(snap.metadata.isExpired(), isFalse);
    final sessService = core_auth.SessionService(
      store: core_auth.InMemorySessionStore(),
    );
    expect((await sessService.save(snap, ctx)).isOk, isTrue);

    recordPass('REQ-03', 'AuthModule Composition & zuraffa_session Re-exports');
  });

  test('REQ-04: Core Firebase Auth Provider Contract', () async {
    final ctx = ZfaContext.root();
    final gateway = _FakeFirebaseGateway();
    addTearDown(gateway.eventsController.close);

    for (final method in core_auth.FirebaseSignInMethod.values) {
      final provider = core_auth.FirebaseAuthProvider(
        gateway: gateway,
        method: method,
      );
      expect(provider, isA<core_auth.CredentialStreamProvider>());
      final res = await provider.signIn(
        const core_auth.AuthCredentials(identifier: '', secret: ''),
        ctx,
      );
      expect(res.isOk, isTrue);
      if (method == core_auth.FirebaseSignInMethod.anonymous) {
        expect(res.valueOrNull?.email, isNull);
        expect(res.valueOrNull?.displayName, isNull);
      }
    }
    expect(gateway.calls, [
      'signInAnonymously',
      'signInWithGoogle',
      'signInWithApple',
    ]);

    final anon = core_auth.FirebaseAuthProvider(gateway: gateway);
    gateway.nextError = const core_auth.FirebaseAuthException(
      'custom-code',
      'unexpected firebase failure',
    );
    final errRes = await anon.signIn(
      const core_auth.AuthCredentials(identifier: '', secret: ''),
      ctx,
    );
    expect(errRes.errorOrNull?.code, 'custom-code');

    final received = <core_auth.AuthResult?>[];
    final errors = <Object>[];
    final sub = anon.credentialStream.listen(received.add, onError: errors.add);
    gateway.eventsController
      ..add(<String, Object?>{'uid': 'u1', 'idToken': 't1'})
      ..add(null)
      ..add('malformed');
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(received.length, 2);
    expect(received.first?.subject, 'u1');
    expect(received.last, isNull);
    expect(errors.single, isA<AppFailure>());

    recordPass('REQ-04', 'Core Firebase Auth Provider Contract');
  });

  test('REQ-05: Platform Interface Port, Verify Token & Binding', () async {
    await authPlatform.resetForTesting();
    const unimpl = UnimplementedAuthPlatform();
    expect(
      (await unimpl.call('ping', const <String, Object?>{})).errorOrNull?.code,
      'platform_unimplemented',
    );
    await unimpl.dispose();

    authPlatform.register(_FakePlatformPort());
    expect((await authPlatform.port.verifyToken('ok')).valueOrNull, isTrue);
    expect((await authPlatform.port.verifyToken('no')).valueOrNull, isFalse);
    expect(
      (await authPlatform.port.verifyToken('malformed')).errorOrNull?.code,
      'auth_platform_malformed',
    );
    await authPlatform.resetForTesting();
    expect(
      (await authPlatform.port.call(
        'ping',
        const <String, Object?>{},
      )).errorOrNull?.code,
      'platform_unimplemented',
    );

    recordPass('REQ-05', 'Platform Interface Port, Verify Token & Binding');
  });

  test('REQ-06: Channel Envelope, Invoke, Listen & Error Mapping', () async {
    Future<Object?> invoke(String method, Map<String, Object?> args) async =>
        switch (method) {
          'ok' => <String, Object?>{'ok': true},
          'bad' => 'not-a-map',
          'throw' => throw StateError('transport down'),
          'noCreds' => <String, Object?>{
            'error': <String, Object?>{
              'code': 'no_credentials',
              'message': 'x',
            },
          },
          'custom' => <String, Object?>{
            'error': <String, Object?>{'code': 'my_code', 'message': 'm'},
          },
          'slow' => await Future<Object?>.delayed(
            const Duration(milliseconds: 150),
            () => <String, Object?>{'late': true},
          ),
          _ => null,
        };

    AppFailure? mapper(String code, String message) => code == 'my_code'
        ? AppFailure.policyDenied(message: message, code: 'mapped')
        : null;

    final ChannelInvoke invokePort = invoke;
    final PlatformErrorMapper mapperHook = mapper;
    final envelope = PlatformAuthEnvelope(
      invoke: invokePort,
      provider: 'p',
      mapNativeError: mapperHook,
      timeout: const Duration(milliseconds: 30),
    );
    expect((await envelope.call('ok', const {})).valueOrNull?['ok'], isTrue);
    expect(
      (await envelope.call('bad', const {})).errorOrNull?.code,
      'malformed_response',
    );
    expect(
      (await envelope.call('throw', const {})).errorOrNull?.code,
      'channel_error',
    );
    expect(
      (await envelope.call('noCreds', const {})).errorOrNull?.code,
      'invalid_credentials',
    );
    expect(
      (await envelope.call('custom', const {})).errorOrNull?.code,
      'mapped',
    );
    expect(
      (await envelope.call('slow', const {})).errorOrNull,
      isA<TimeoutFailure>(),
    );

    final controller = StreamController<Object?>.broadcast();
    Stream<Object?> listen(String m, Map<String, Object?> a) =>
        controller.stream;
    final ChannelListen listenPort = listen;
    final seen = <Object?>[];
    final sub = listenPort('evt', const {}).listen(seen.add);
    controller.add(<String, Object?>{'v': 1});
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    await controller.close();
    expect(seen, [
      <String, Object?>{'v': 1},
    ]);

    recordPass('REQ-06', 'Channel Envelope, Invoke, Listen & Error Mapping');
  });

  test('REQ-07: Android Adapter Offline Verification', () async {
    final ctx = ZfaContext.root();
    final kv = <String, String>{};
    final channel = AndroidAuthChannel(
      invoke: (method, args) => switch (method) {
        'getCredential' => <String, Object?>{
          'accessToken': 'and-tok',
          'subject': 'and-sub',
        },
        'secureWrite' => () {
          kv[args['key'] as String] = args['value'] as String;
          return <String, Object?>{'written': true};
        }(),
        'secureRead' =>
          kv[args['key'] as String] == null
              ? null
              : <String, Object?>{'value': kv[args['key'] as String]},
        'secureDelete' => <String, Object?>{
          'deleted': kv.remove(args['key'] as String) != null,
        },
        _ => null,
      },
    );
    const context = AndroidAuthContext(
      packageName: 'dev.zuraffa.test',
      signatureHash: 'sig',
    );
    final provider = AndroidCredentialAuthProvider(
      channel: channel,
      context: context,
    );
    expect(
      (await provider.signIn(
        const core_auth.AuthCredentials(identifier: 'a', secret: 'b'),
        ctx,
      )).valueOrNull?.subject,
      'and-sub',
    );
    final store = AndroidSecureSessionStore(channel: channel);
    expect((await store.save(_snapshot('a1'), ctx)).isOk, isTrue);
    expect((await store.load('a1', ctx)).valueOrNull?.metadata.id, 'a1');
    expect((await store.delete('a1', ctx)).valueOrNull, isTrue);
    final creds = AndroidSecureCredentialProvider(channel: channel);
    expect((await creds.write('k', 'v')).isOk, isTrue);
    expect((await creds.read('k')).valueOrNull, 'v');
    expect((await creds.delete('k')).isOk, isTrue);
    expect(
      const AndroidAuthException('timeout', 't', recoverable: true).toFailure(),
      isA<TimeoutFailure>(),
    );

    recordPass('REQ-07', 'Android Adapter Offline Verification');
  });

  test('REQ-08: iOS Adapter & Keychain Policy Offline Verification', () async {
    final ctx = ZfaContext.root();
    final kv = <String, String>{};
    String? lastAccessibility;
    final channel = IosAuthChannel(
      invoke: (method, args) {
        if (method == 'authorize') {
          return <String, Object?>{
            'accessToken': 'ios-tok',
            'subject': 'ios-sub',
          };
        }
        if (method == 'secureWrite') {
          lastAccessibility = args['accessibility'] as String?;
          kv[args['key'] as String] = args['value'] as String;
          return <String, Object?>{'written': true};
        }
        if (method == 'secureRead') {
          final v = kv[args['key'] as String];
          return v == null ? null : <String, Object?>{'value': v};
        }
        if (method == 'secureDelete') {
          return <String, Object?>{
            'deleted': kv.remove(args['key'] as String) != null,
          };
        }
        return null;
      },
    );
    const context = IosAuthContext(bundleId: 'dev.zuraffa.ios', teamId: 'T1');
    final provider = IosCredentialAuthProvider(
      channel: channel,
      context: context,
    );
    expect(
      (await provider.signIn(
        const core_auth.AuthCredentials(identifier: 'a', secret: 'b'),
        ctx,
      )).valueOrNull?.subject,
      'ios-sub',
    );
    final store = IosKeychainSessionStore(
      channel: channel,
      policy: const IosKeychainPolicy.whenUnlocked(),
    );
    expect((await store.save(_snapshot('i1'), ctx)).isOk, isTrue);
    expect(lastAccessibility, 'whenUnlocked');
    expect((await store.load('missing', ctx)).valueOrNull, isNull);
    final badStore = IosKeychainSessionStore(
      channel: channel,
      policy: const IosKeychainPolicy.custom('bad'),
    );
    expect(
      (await badStore.save(_snapshot('i2'), ctx)).errorOrNull?.code,
      'invalid_policy',
    );
    final creds = IosSecureCredentialProvider(channel: channel);
    expect((await creds.write('k', 'v')).isOk, isTrue);
    expect((await creds.read('k')).valueOrNull, 'v');
    expect((await creds.delete('k')).isOk, isTrue);
    expect(
      const IosAuthException(
        'biometry_lockout',
        'lock',
        recoverable: true,
      ).toFailure(),
      isA<PolicyDeniedFailure>(),
    );

    recordPass('REQ-08', 'iOS Adapter & Keychain Policy Offline Verification');
  });

  test('REQ-09: macOS Adapter & Partition Keychain Offline', () async {
    final ctx = ZfaContext.root();
    final kv = <String, String>{};
    List<Object?>? lastPartitions;
    final channel = MacosAuthChannel(
      invoke: (method, args) {
        if (method == 'authorize') {
          return <String, Object?>{
            'accessToken': 'mac-tok',
            'subject': 'mac-sub',
          };
        }
        if (method == 'secureWrite') {
          lastPartitions = args['partitions'] as List<Object?>?;
          final owner = (lastPartitions != null && lastPartitions!.isNotEmpty)
              ? lastPartitions!.first as String
              : 'default';
          kv['$owner|${args['key']}'] = args['value'] as String;
          return <String, Object?>{'written': true};
        }
        if (method == 'secureRead') {
          final key = args['key'] as String;
          final hit = kv.entries.where((e) => e.key.endsWith('|$key'));
          return hit.isEmpty
              ? null
              : <String, Object?>{'value': hit.first.value};
        }
        if (method == 'secureDelete') {
          final key = args['key'] as String;
          final keys = kv.keys.where((k) => k.endsWith('|$key')).toList();
          for (final k in keys) {
            kv.remove(k);
          }
          return <String, Object?>{'deleted': keys.isNotEmpty};
        }
        return null;
      },
    );
    const context = MacosAuthContext(bundleId: 'dev.zuraffa.mac', teamId: 'T2');
    final provider = MacosCredentialAuthProvider(
      channel: channel,
      context: context,
    );
    expect(
      (await provider.signIn(
        const core_auth.AuthCredentials(identifier: 'a', secret: 'b'),
        ctx,
      )).valueOrNull?.subject,
      'mac-sub',
    );
    final store = MacosKeychainSessionStore(channel: channel, context: context);
    expect((await store.save(_snapshot('m1'), ctx)).isOk, isTrue);
    expect(lastPartitions, ['dev.zuraffa.mac']);
    expect((await store.load('m1', ctx)).valueOrNull?.metadata.id, 'm1');
    final creds = MacosSecureCredentialProvider(
      channel: channel,
      context: context,
    );
    expect((await creds.write('k', 'v')).isOk, isTrue);
    expect((await creds.read('k')).valueOrNull, 'v');
    expect((await creds.delete('k')).isOk, isTrue);
    expect(
      const MacosAuthException(
        'entitlement_missing',
        'e',
        recoverable: false,
      ).toFailure(),
      isA<PolicyDeniedFailure>(),
    );

    recordPass('REQ-09', 'macOS Adapter & Partition Keychain Offline');
  });

  test('REQ-10: Firebase Adapter Channel & Re-export Parity', () async {
    expect(
      identical(
        fb_auth.CredentialStreamProvider,
        core_auth.CredentialStreamProvider,
      ),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthGateway, core_auth.FirebaseAuthGateway),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthProvider, core_auth.FirebaseAuthProvider),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseAuthException, core_auth.FirebaseAuthException),
      isTrue,
    );
    expect(
      identical(fb_auth.FirebaseSignInMethod, core_auth.FirebaseSignInMethod),
      isTrue,
    );
    expect(
      fb_auth.FirebasePluginsGateway.protocolCode(StateError('boom')),
      'provider_error',
    );

    final events = StreamController<Object?>.broadcast();
    final channel = fb_auth.FirebaseAuthChannel(
      invoke: (method, args) => <String, Object?>{
        'uid': 'fb-1',
        'idToken': 'fb-tok',
      },
      listen: (method, args) => events.stream,
    );
    final res = await channel.call('signInAnonymously', const {});
    expect(res.valueOrNull?['uid'], 'fb-1');
    await events.close();

    recordPass('REQ-10', 'Firebase Adapter Channel & Re-export Parity');
  });

  test('REQ-11: Pub.dev Example Hygiene Across All 6 Packages', () {
    final siblingDirs = [
      'packages/zuraffa_auth/example',
      'packages/zuraffa_auth_platform_interface/example',
      'packages/zuraffa_auth_android/example',
      'packages/zuraffa_auth_ios/example',
      'packages/zuraffa_auth_macos/example',
      'packages/zuraffa_auth_firebase/example',
    ];
    for (final rel in siblingDirs) {
      final pubspec = File('../../../../$rel/pubspec.yaml');
      // Running from packages/zuraffa_auth/example -> ../../../ is repo root.
      final resolved = pubspec.existsSync()
          ? pubspec
          : File('../../../$rel/pubspec.yaml');
      expect(
        resolved.existsSync(),
        isTrue,
        reason: 'Missing example pubspec at $rel/pubspec.yaml',
      );
      final text = resolved.readAsStringSync();
      expect(text, contains('publish_to:'));
      expect(text, contains('path: ../'));
    }

    final readme = File('README.md').readAsStringSync();
    expect(readme.contains('`AuthException`'), isFalse);
    expect(readme, contains('AuthFailures'));
    expect(readme, contains('AuthModule'));
    expect(readme, contains('AuthIdentity'));

    recordPass('REQ-11', 'Pub.dev Example Hygiene Across All 6 Packages');
  });
}
