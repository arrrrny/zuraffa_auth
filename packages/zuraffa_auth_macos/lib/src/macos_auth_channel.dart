import 'dart:async';

import 'package:zuraffa_auth_platform/zuraffa_auth_platform.dart';

import 'macos_auth_exception.dart';

/// The macOS channel: the shared [PlatformAuthEnvelope] machinery with the
/// macOS taxonomy as a pure data set.
class MacosAuthChannel {
  /// Native codes that map recoverable; everything else (including
  /// `keychain_unavailable`, `entitlement_missing` and unknown codes) is
  /// non-recoverable, preserved verbatim. `no_credentials` maps in the core
  /// to `invalid_credentials`.
  static const Set<String> recoverableCodes = {
    'user_cancelled',
    'interaction_not_allowed',
    'timeout',
  };

  final ChannelInvoke invoke;
  final Duration timeout;

  const MacosAuthChannel({
    required this.invoke,
    this.timeout = const Duration(seconds: 30),
  });

  Future<Map<String, Object?>?> call(String method, Map<String, Object?> args) =>
      PlatformAuthEnvelope(
        invoke: invoke,
        timeout: timeout,
        onTyped: MacosAuthException.new,
        mapNativeError: _mapNativeError,
      ).call(method, args);

  static Exception _mapNativeError(String code, String message) =>
      MacosAuthException(
        code,
        message,
        recoverable: recoverableCodes.contains(code),
      );
}
