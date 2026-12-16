import 'dart:async';

import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'macos_auth_exception.dart';

/// The macOS channel: the shared [PlatformAuthEnvelope] machinery with the
/// macOS taxonomy as a pure data set.
class MacosAuthChannel implements AuthPlatformPort {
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

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => PlatformAuthEnvelope(
    invoke: invoke,
    provider: 'macos',
    timeout: timeout,
    mapNativeError: _mapNativeError,
  ).call(method, args);

  static AppFailure _mapNativeError(String code, String message) =>
      MacosAuthException(
        code,
        message,
        recoverable: recoverableCodes.contains(code),
      ).toFailure();

  /// Installs this adapter as the process-wide [authPlatform] port.
  static void registerWith({
    required ChannelInvoke invoke,
    Duration timeout = const Duration(seconds: 30),
  }) {
    authPlatform.register(MacosAuthChannel(invoke: invoke, timeout: timeout));
  }

  @override
  Future<void> dispose() async {}
}
