import 'package:test/test.dart';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/testing.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// A port that records its release: the conformance suite proves
/// `AuthModule.stop()` disposes the platform contract it drove.
final class _RecordingPort implements AuthPlatformPort {
  int disposeCount = 0;

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async => Ok(<String, Object?>{'method': method});

  @override
  Future<void> dispose() async => disposeCount++;
}

/// The zuraffa_auth adapter contract, driven by the kernel's suite
/// (zuraffa_core#362): the real module owns the platform lifecycle.
final class _AuthSubject implements ZfaPlatformConformanceSubject {
  _AuthSubject() {
    _module = AuthModule(platform: _registry);
  }

  final ZfaPlatformPortRegistry<AuthPlatformPort> _registry =
      ZfaPlatformPortRegistry<AuthPlatformPort>(UnimplementedAuthPlatform.new);
  late final AuthModule _module;
  final _RecordingPort _port = _RecordingPort();

  @override
  String get name => 'zuraffa_auth';

  @override
  ZfaModule get module => _module;

  @override
  ZfaContext liveContext() => ZfaContext.root();

  @override
  ZfaContext cancelledContext() {
    final context = ZfaContext.root();
    context.cancellation.cancel('cancelled by the conformance suite');
    return context;
  }

  @override
  Future<Result<Object?, AppFailure>> invoke(ZfaContext context) async {
    // An adapter entry point checks the context before it touches the
    // platform, so a cancelled call never reaches the channel.
    final abort = context.abortFailure;
    if (abort != null) return Err<Object?, AppFailure>(abort);
    final result = await _registry.port.call('ping', const <String, Object?>{});
    return result.map<Object?>((payload) => payload);
  }

  // The two shapes the platform boundary can deliver, declared so the
  // suite's taxonomy check is not vacuous (zuraffa_core#362).
  @override
  Map<Object, String> get platformErrors => <Object, String>{
    AppFailure.unexpected(
      message: 'the platform refused the call',
      code: zfaPlatformChannelErrorCode,
    ): zfaPlatformChannelErrorCode,
    StateError('no Auth host is registered'): zfaPlatformNativeErrorCode,
  };

  @override
  ZfaPlatformPort? registerWith() {
    _registry.register(_port);
    return _registry.port;
  }

  @override
  int get liveResourceCount => _port.disposeCount == 0 ? 1 : 0;
}

void main() {
  const harness = ZfaConformanceHarness(
    group: group,
    test: test,
    expectEqual: expect,
    fail: fail,
    addTearDown: addTearDown,
  );
  ZfaPlatformConformanceSuite(harness: harness, subject: _AuthSubject()).run();
}
