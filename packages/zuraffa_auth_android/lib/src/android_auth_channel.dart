import 'dart:async';

import 'package:zuraffa_auth_platform/zuraffa_auth_platform.dart';

import 'android_auth_exception.dart';

/// The Android channel: the shared [PlatformAuthEnvelope] machinery with the
/// Android taxonomy as a pure data set.
class AndroidAuthChannel {
  /// Native codes that map recoverable; everything else (including
  /// `crypto_failed` and unknown codes) is non-recoverable, preserved
  /// verbatim. `no_credentials` maps in the core to `invalid_credentials`.
  static const Set<String> recoverableCodes = {
    'user_cancelled',
    'api_unavailable',
    'timeout',
  };

  final ChannelInvoke invoke;
  final Duration timeout;

  const AndroidAuthChannel({
    required this.invoke,
    this.timeout = const Duration(seconds: 30),
  });

  Future<Map<String, Object?>?> call(String method, Map<String, Object?> args) =>
      PlatformAuthEnvelope(
        invoke: invoke,
        timeout: timeout,
        onTyped: AndroidAuthException.new,
        mapNativeError: _mapNativeError,
      ).call(method, args);

  static Exception _mapNativeError(String code, String message) =>
      AndroidAuthException(
        code,
        message,
        recoverable: recoverableCodes.contains(code),
      );
}
