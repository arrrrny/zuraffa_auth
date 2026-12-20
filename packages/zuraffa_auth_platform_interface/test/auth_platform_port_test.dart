import 'package:test/test.dart';

import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

final class _RecordingPort implements AuthPlatformPort {
  int disposeCount = 0;
  final List<String> calls = [];

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    calls.add(method);
    return Ok({'method': method, ...args});
  }

  @override
  Future<void> dispose() async => disposeCount++;
}

/// A port whose `verifyToken` answer is scripted, for the extension's decode.
final class _ScriptedVerifyPort implements AuthPlatformPort {
  _ScriptedVerifyPort(this.answer) : failure = null;

  /// A port whose `verifyToken` call fails with [failure].
  _ScriptedVerifyPort.failing(this.failure) : answer = null;

  final Map<String, Object?>? answer;
  final AppFailure? failure;

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    if (method != 'verifyToken') {
      return Err(
        AppFailure.unexpected(
          message: 'unexpected $method',
          code: 'unexpected',
        ),
      );
    }
    final failure = this.failure;
    if (failure != null) return Err(failure);
    return Ok(answer);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('U1: the process-wide port is a resettable registry', () {
    tearDown(() async {
      await authPlatform.resetForTesting();
    });

    test(
      'an unregistered port answers a typed unimplemented failure',
      () async {
        final result = await authPlatform.port.call('signIn', const {});
        expect(result.valueOrNull, isNull);
        expect(result.errorOrNull?.code, 'platform_unimplemented');
      },
    );

    test('register installs an adapter and reset disposes it', () async {
      final fake = _RecordingPort();
      authPlatform.register(fake);
      final result = await authPlatform.port.call('signIn', const {'x': 1});
      expect(result.valueOrNull, {'method': 'signIn', 'x': 1});
      expect(fake.calls, ['signIn']);

      await authPlatform.resetForTesting();
      expect(fake.disposeCount, 1);
      expect(authPlatform.port, isA<UnimplementedAuthPlatform>());
    });
  });

  group('U2: the registry lifecycle', () {
    test('dispose releases the port once and closes the registry', () async {
      final fake = _RecordingPort();
      final registry = ZfaPlatformPortRegistry<AuthPlatformPort>(
        _RecordingPort.new,
      );
      registry.register(fake);
      await registry.dispose();
      expect(fake.disposeCount, 1);
      await registry.dispose();
      expect(fake.disposeCount, 1);
      expect(() => registry.port, throwsStateError);
    });

    test(
      'resetForTesting keeps the registry open and creates a fresh port',
      () async {
        final first = _RecordingPort();
        final second = _RecordingPort();
        var created = first;
        final registry = ZfaPlatformPortRegistry<AuthPlatformPort>(
          () => created,
        );
        registry.register(first);
        created = second;
        await registry.resetForTesting();
        expect(first.disposeCount, 1);
        expect(registry.port, same(second));
      },
    );
  });

  group('U3: verifyToken keeps the platform answer typed', () {
    test('a boolean valid field is the answer', () async {
      final result = await _ScriptedVerifyPort({
        'valid': true,
      }).verifyToken('token');
      expect(result.valueOrNull, isTrue);
    });

    test('a rejected token answers false, not a failure', () async {
      final result = await _ScriptedVerifyPort({
        'valid': false,
      }).verifyToken('token');
      expect(result.valueOrNull, isFalse);
    });

    test('a payload without a boolean valid is a boundary failure', () async {
      final result = await _ScriptedVerifyPort({
        'sub': 'x',
      }).verifyToken('token');
      expect(result.errorOrNull?.code, 'auth_platform_malformed');
    });

    test('a null payload is a boundary failure', () async {
      final result = await _ScriptedVerifyPort(null).verifyToken('token');
      expect(result.errorOrNull?.code, 'auth_platform_malformed');
    });

    test('a platform failure is preserved, not decoded', () async {
      final failure = AppFailure.unexpected(
        message: 'the channel is down',
        code: 'platform_down',
      );
      final result = await _ScriptedVerifyPort.failing(
        failure,
      ).verifyToken('token');
      expect(result.errorOrNull, same(failure));
    });
  });
}
