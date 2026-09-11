import 'dart:async';

import 'package:zuraffa_auth_platform/zuraffa_auth_platform.dart';

import 'ios_auth_exception.dart';

/// The iOS channel: the shared [PlatformAuthEnvelope] machinery with the iOS
/// taxonomy as a pure data set.
class IosAuthChannel {
  /// Native codes that map recoverable; everything else (including
  /// `keychain_unavailable` and unknown codes) is non-recoverable, preserved
  /// verbatim. `no_credentials` maps in the core to `invalid_credentials`.
  static const Set<String> recoverableCodes = {
    'user_cancelled',
    'biometry_lockout',
    'timeout',
  };

  final ChannelInvoke invoke;
  final Duration timeout;

  const IosAuthChannel({
    required this.invoke,
    this.timeout = const Duration(seconds: 30),
  });

  Future<Map<String, Object?>?> call(String method, Map<String, Object?> args) =>
      PlatformAuthEnvelope(
        invoke: invoke,
        timeout: timeout,
        onTyped: IosAuthException.new,
        mapNativeError: _mapNativeError,
      ).call(method, args);

  static Exception _mapNativeError(String code, String message) =>
      IosAuthException(
        code,
        message,
        recoverable: recoverableCodes.contains(code),
      );
}
