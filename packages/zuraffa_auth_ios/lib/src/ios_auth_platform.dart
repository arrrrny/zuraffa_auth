import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'ios_auth_channel.dart';
import 'ios_keychain_policy.dart';
import 'ios_secure_credential_service.dart';

/// The iOS [ZuraffaAuthPlatform]: the federated port an app registers,
/// backed by one injected [IosAuthChannel].
///
/// [credentials] is the Keychain-backed [SecureCredentialService]; every other
/// platform call is forwarded verbatim to the channel.
final class IosAuthPlatform extends ZuraffaAuthPlatform {
  IosAuthPlatform({
    required IosAuthChannel channel,
    IosKeychainPolicy policy = const IosKeychainPolicy.afterFirstUnlock(),
    SecureCredentialService? credentials,
  }) : _channel = channel,
       credentials =
           credentials ??
           IosSecureCredentialService(channel: channel, policy: policy);

  final IosAuthChannel _channel;

  @override
  final SecureCredentialService credentials;

  /// Installs this platform as the registered port.
  static void registerWith({
    required IosAuthChannel channel,
    IosKeychainPolicy policy = const IosKeychainPolicy.afterFirstUnlock(),
  }) {
    ZuraffaAuthPlatform.instance = IosAuthPlatform(
      channel: channel,
      policy: policy,
    );
  }

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => _channel.call(method, args);
}
