import 'package:zuraffa_core/zuraffa_core.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';

/// The macOS [SecureCredentialService]: secrets held by the data-protection
/// Keychain through the injected [MacosAuthChannel], every call carrying the
/// declared [dataProtection] flavor and every write partition-scoped to the
/// [context]'s bundle id (zuraffa_core#346).
class MacosSecureCredentialService implements SecureCredentialService {
  /// The channel every credential call travels over.
  final MacosAuthChannel channel;

  /// The app identity partition-scoping every write.
  final MacosAuthContext context;

  /// Whether the data-protection Keychain flavor is requested.
  final bool dataProtection;

  const MacosSecureCredentialService({
    required this.channel,
    this.context = const MacosAuthContext(
      bundleId: 'unknown',
      teamId: 'unknown',
    ),
    this.dataProtection = true,
  });

  /// FR-008: the declared keychain flavor travels on every call.
  Map<String, Object?> get _flavorArgs => {'dataProtection': dataProtection};

  @override
  Future<Result<String?, AppFailure>> read(String key) async {
    final result = await channel.call('secureRead', {
      'key': key,
      ..._flavorArgs,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    final value = result.valueOrNull?['value'];
    return Ok(value is String ? value : null);
  }

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    final result = await channel.call('secureWrite', {
      'key': key,
      'value': secret,
      ..._flavorArgs,
      'partitions': [context.bundleId],
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<void, AppFailure>> delete(String key) async {
    final result = await channel.call('secureDelete', {
      'key': key,
      ..._flavorArgs,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }
}
