import 'package:zuraffa_core/zuraffa_core.dart';

import 'android_auth_channel.dart';

/// The Android [SecureCredentialService]: secrets held by the Android
/// Keystore-backed storage (the native embedder's encrypted store) through
/// the injected [AndroidAuthChannel] (zuraffa_core#346).
///
/// It is the credential half of the platform port the session store's
/// encrypted storage already uses: every call is one `secure*` method, and a
/// native or transport failure crosses back as a typed [AppFailure].
class AndroidSecureCredentialService implements SecureCredentialService {
  /// The channel every credential call travels over.
  final AndroidAuthChannel channel;

  const AndroidSecureCredentialService({required this.channel});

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
