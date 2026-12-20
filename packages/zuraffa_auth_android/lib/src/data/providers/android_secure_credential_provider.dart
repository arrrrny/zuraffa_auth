import 'package:zuraffa_core/zuraffa_core.dart';

import '../../android_auth_channel.dart';

/// The Android Keystore-backed [SecureCredentialService]: one secret per
/// [key], held in the platform's encrypted storage through the injected
/// [AndroidAuthChannel].
///
/// Every call answers a typed [Result] instead of throwing across the
/// protected-storage boundary (AGENTS.md rule 4): a missing entry is
/// `Ok(null)`, a refused platform call is an `Err` carrying its
/// [AppFailure].
class AndroidSecureCredentialProvider implements SecureCredentialService {
  /// The namespace this service owns in the shared secure store.
  static const String keyPrefix = 'auth-credential:';

  /// The channel the Keystore operations travel over.
  final AndroidAuthChannel channel;

  const AndroidSecureCredentialProvider({required this.channel});

  @override
  Future<Result<String?, AppFailure>> read(String key) async {
    final result = await channel.call('secureRead', {'key': '$keyPrefix$key'});
    return result.map((payload) {
      final value = payload?['value'];
      return value is String ? value : null;
    });
  }

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    final result = await channel.call('secureWrite', {
      'key': '$keyPrefix$key',
      'value': secret,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<void, AppFailure>> delete(String key) async {
    final result = await channel.call('secureDelete', {
      'key': '$keyPrefix$key',
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }
}
