import 'dart:async';

import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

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

  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => PlatformAuthEnvelope(
    invoke: invoke,
    provider: 'ios',
    timeout: timeout,
    mapNativeError: _mapNativeError,
  ).call(method, args);

  static AppFailure _mapNativeError(String code, String message) =>
      IosAuthException(
        code,
        message,
        recoverable: recoverableCodes.contains(code),
      ).toFailure();
}
