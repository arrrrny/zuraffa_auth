import 'package:zuraffa_core/zuraffa_core.dart';

import 'ios_auth_channel.dart';
import 'ios_keychain_policy.dart';

/// The iOS [SecureCredentialService]: secrets held by the Keychain through
/// the injected [IosAuthChannel], every write carrying the declared
/// accessibility [policy] (zuraffa_core#346).
class IosSecureCredentialService implements SecureCredentialService {
  /// The channel every credential call travels over.
  final IosAuthChannel channel;

  /// The Keychain accessibility attached to every write.
  final IosKeychainPolicy policy;

  const IosSecureCredentialService({
    required this.channel,
    this.policy = const IosKeychainPolicy.afterFirstUnlock(),
  });

  @override
  Future<Result<String?, AppFailure>> read(String key) async {
    final result = await channel.call('secureRead', {'key': key});
    if (result.isErr) return Err(result.errorOrNull!);
    final value = result.valueOrNull?['value'];
    return Ok(value is String ? value : null);
  }

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    final result = await channel.call('secureWrite', {
      'key': key,
      'value': secret,
      'accessibility': policy.value,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<void, AppFailure>> delete(String key) async {
    final result = await channel.call('secureDelete', {'key': key});
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }
}
