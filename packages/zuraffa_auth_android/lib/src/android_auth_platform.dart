import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'android_auth_channel.dart';
import 'android_secure_credential_service.dart';

/// The Android [ZuraffaAuthPlatform]: the federated port an app registers,
/// backed by one injected [AndroidAuthChannel].
///
/// [credentials] is the Keystore-backed [SecureCredentialService]; every other
/// platform call is forwarded verbatim to the channel.
final class AndroidAuthPlatform extends ZuraffaAuthPlatform {
  AndroidAuthPlatform({
    required AndroidAuthChannel channel,
    SecureCredentialService? credentials,
  }) : _channel = channel,
       credentials =
           credentials ?? AndroidSecureCredentialService(channel: channel);

  final AndroidAuthChannel _channel;

  @override
  final SecureCredentialService credentials;

  /// Installs this platform as the registered port.
  static void registerWith({required AndroidAuthChannel channel}) {
    ZuraffaAuthPlatform.instance = AndroidAuthPlatform(channel: channel);
  }

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => _channel.call(method, args);
}
