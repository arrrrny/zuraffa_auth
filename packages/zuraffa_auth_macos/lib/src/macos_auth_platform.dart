import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';
import 'macos_secure_credential_service.dart';

/// The macOS [ZuraffaAuthPlatform]: the federated port an app registers,
/// backed by one injected [MacosAuthChannel].
///
/// [credentials] is the data-protection Keychain
/// [SecureCredentialService]; every other platform call is forwarded verbatim
/// to the channel.
final class MacosAuthPlatform extends ZuraffaAuthPlatform {
  MacosAuthPlatform({
    required MacosAuthChannel channel,
    MacosAuthContext context = const MacosAuthContext(
      bundleId: 'unknown',
      teamId: 'unknown',
    ),
    bool dataProtection = true,
    SecureCredentialService? credentials,
  }) : _channel = channel,
       credentials =
           credentials ??
           MacosSecureCredentialService(
             channel: channel,
             context: context,
             dataProtection: dataProtection,
           );

  final MacosAuthChannel _channel;

  @override
  final SecureCredentialService credentials;

  /// Installs this platform as the registered port.
  static void registerWith({
    required MacosAuthChannel channel,
    MacosAuthContext context = const MacosAuthContext(
      bundleId: 'unknown',
      teamId: 'unknown',
    ),
    bool dataProtection = true,
  }) {
    ZuraffaAuthPlatform.instance = MacosAuthPlatform(
      channel: channel,
      context: context,
      dataProtection: dataProtection,
    );
  }

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => _channel.call(method, args);
}
