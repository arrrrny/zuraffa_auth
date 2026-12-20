import 'package:zuraffa_core/zuraffa_core.dart';

import '../../ios_auth_channel.dart';
import '../../ios_keychain_policy.dart';

/// The iOS Keychain-backed [SecureCredentialService]: one secret per [key],
/// every write carrying the declared accessibility [policy].
///
/// Every call answers a typed [Result] instead of throwing across the
/// Keychain boundary (AGENTS.md rule 4): a missing entry is `Ok(null)`, a
/// refused Keychain call is an `Err` carrying its [AppFailure].
class IosSecureCredentialProvider implements SecureCredentialService {
  /// The namespace this service owns in the shared Keychain.
  static const String servicePrefix = 'zuraffa-auth.credential.';

  /// The channel the Keychain operations travel over.
  final IosAuthChannel channel;

  /// The accessibility policy attached to every write.
  final IosKeychainPolicy policy;

  const IosSecureCredentialProvider({
    required this.channel,
    this.policy = const IosKeychainPolicy.afterFirstUnlock(),
  });

  @override
  Future<Result<String?, AppFailure>> read(String key) async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$key',
    });
    return result.map((payload) {
      final value = payload?['value'];
      return value is String ? value : null;
    });
  }

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    if (!policy.isKnown) {
      return Err(
        AppFailure.storage(
          message:
              '"${policy.value}" is not a known accessibility policy '
              '(known: ${IosKeychainPolicy.knownValues.join(", ")})',
          code: 'invalid_policy',
        ),
      );
    }
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix$key',
      'value': secret,
      'accessibility': policy.value,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<void, AppFailure>> delete(String key) async {
    final result = await channel.call('secureDelete', {
      'key': '$servicePrefix$key',
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }
}
