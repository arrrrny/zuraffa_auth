import 'dart:async';
import 'dart:io';

import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

final class _FakeAuthPlatformPort implements AuthPlatformPort {
  _FakeAuthPlatformPort(this._handler);

  final Future<Result<Map<String, Object?>?, AppFailure>> Function(
    String method,
    Map<String, Object?> args,
  )
  _handler;

  int disposeCount = 0;

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => _handler(method, args);

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

Future<void> main() async {
  final results = <String>[];

  // REQ-05: Platform Port, Default Unimplemented Behavior & VerifyToken
  final defaultPort = const UnimplementedAuthPlatform();
  final unimplRes = await defaultPort.call('ping', const <String, Object?>{});
  _expect(unimplRes.isErr, 'UnimplementedAuthPlatform must return Err');
  _expect(
    unimplRes.errorOrNull?.code == 'platform_unimplemented',
    'Expected platform_unimplemented code, got ${unimplRes.errorOrNull?.code}',
  );
  await defaultPort.dispose();

  // Exercise the global authPlatform registry and resetForTesting.
  await authPlatform.resetForTesting();
  final initialFromRegistry = await authPlatform.port.call(
    'ping',
    const <String, Object?>{},
  );
  _expect(
    initialFromRegistry.errorOrNull?.code == 'platform_unimplemented',
    'Default authPlatform registry should start unimplemented',
  );

  final fakePort = _FakeAuthPlatformPort((method, args) async {
    if (method == 'verifyToken') {
      final token = args['token'];
      if (token == 'valid-token') {
        return const Ok<Map<String, Object?>?, AppFailure>({'valid': true});
      }
      if (token == 'malformed-token') {
        return const Ok<Map<String, Object?>?, AppFailure>({'valid': 'yes'});
      }
      return const Ok<Map<String, Object?>?, AppFailure>({'valid': false});
    }
    return Ok<Map<String, Object?>?, AppFailure>({'echo': method});
  });

  authPlatform.register(fakePort);
  final validVerify = await authPlatform.port.verifyToken('valid-token');
  _expect(validVerify.valueOrNull == true, 'valid-token should verify true');

  final invalidVerify = await authPlatform.port.verifyToken('bad-token');
  _expect(invalidVerify.valueOrNull == false, 'bad-token should verify false');

  final malformedVerify = await authPlatform.port.verifyToken(
    'malformed-token',
  );
  _expect(
    malformedVerify.errorOrNull?.code == 'auth_platform_malformed',
    'Non-boolean valid field must yield auth_platform_malformed',
  );

  await authPlatform.resetForTesting();
  final afterReset = await authPlatform.port.call(
    'ping',
    const <String, Object?>{},
  );
  _expect(
    afterReset.errorOrNull?.code == 'platform_unimplemented',
    'resetForTesting must restore UnimplementedAuthPlatform',
  );
  results.add(
    '[PASS] REQ-05: AuthPlatformPort, UnimplementedAuthPlatform, '
    'AuthPlatformVerifyToken, authPlatform',
  );

  // REQ-06: Channel Envelope, ChannelInvoke, ChannelListen & PlatformErrorMapper
  Future<Object?> fakeInvoke(String method, Map<String, Object?> args) async {
    switch (method) {
      case 'ok':
        return <String, Object?>{'token': 't-1'};
      case 'null':
        return null;
      case 'nonMap':
        return 'not-a-map';
      case 'throw':
        throw StateError('boom');
      case 'noCreds':
        return <String, Object?>{
          'error': <String, Object?>{
            'code': 'no_credentials',
            'message': 'none found',
          },
        };
      case 'custom':
        return <String, Object?>{
          'error': <String, Object?>{
            'code': 'custom_code',
            'message': 'custom msg',
          },
        };
      case 'hang':
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return <String, Object?>{'late': true};
      default:
        return <String, Object?>{'method': method};
    }
  }

  AppFailure? mapper(String code, String message) {
    if (code == 'custom_code') {
      return AppFailure.policyDenied(
        message: 'mapped:$message',
        code: 'mapped_custom',
      );
    }
    return null;
  }

  final ChannelInvoke invokePort = fakeInvoke;
  final PlatformErrorMapper mapperHook = mapper;
  final envelope = PlatformAuthEnvelope(
    invoke: invokePort,
    provider: 'example-platform',
    mapNativeError: mapperHook,
    timeout: const Duration(milliseconds: 40),
  );

  final okRes = await envelope.call('ok', const <String, Object?>{});
  _expect(okRes.valueOrNull?['token'] == 't-1', 'ok payload must decode');

  final nullRes = await envelope.call('null', const <String, Object?>{});
  _expect(nullRes.isOk && nullRes.valueOrNull == null, 'null payload -> Ok');

  final nonMapRes = await envelope.call('nonMap', const <String, Object?>{});
  _expect(
    nonMapRes.errorOrNull?.code == 'malformed_response',
    'non-map payload must yield malformed_response',
  );

  final throwRes = await envelope.call('throw', const <String, Object?>{});
  _expect(
    throwRes.errorOrNull?.code == 'channel_error',
    'thrown error must yield channel_error',
  );

  final noCredsRes = await envelope.call('noCreds', const <String, Object?>{});
  _expect(
    noCredsRes.errorOrNull?.code == 'invalid_credentials',
    'no_credentials must map to invalid_credentials',
  );

  final customRes = await envelope.call('custom', const <String, Object?>{});
  _expect(
    customRes.errorOrNull is PolicyDeniedFailure &&
        customRes.errorOrNull?.code == 'mapped_custom',
    'PlatformErrorMapper hook must override default mapping',
  );

  final timeoutRes = await envelope.call('hang', const <String, Object?>{});
  _expect(
    timeoutRes.errorOrNull is TimeoutFailure &&
        timeoutRes.errorOrNull?.code == 'timeout',
    'slow invoke must yield typed timeout',
  );

  // Verify ChannelListen typedef contract with an offline broadcast stream.
  final controller = StreamController<Object?>.broadcast();
  Stream<Object?> fakeListen(String method, Map<String, Object?> args) =>
      controller.stream;
  final ChannelListen listenPort = fakeListen;
  final events = <Object?>[];
  final sub = listenPort(
    'credentialChanges',
    const <String, Object?>{},
  ).listen(events.add);
  controller.add(<String, Object?>{'uid': 'u-1'});
  controller.add(null);
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  await controller.close();
  _expect(events.length == 2, 'ChannelListen should emit 2 events');
  _expect(events.last == null, 'ChannelListen should allow null sign-out');

  results.add(
    '[PASS] REQ-06: ChannelInvoke, ChannelListen, PlatformErrorMapper, '
    'PlatformAuthEnvelope',
  );

  for (final line in results) {
    stdout.writeln(line);
  }
  stdout.writeln('ALL CHECKS PASSED');
}
