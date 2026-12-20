import 'package:zuraffa_core/zuraffa_core.dart';

import '../../macos_auth_channel.dart';
import '../../macos_auth_context.dart';

/// The macOS data-protection Keychain [SecureCredentialService]: one secret
/// per [key], every call carrying the declared [dataProtection] flavor and
/// every write partition-scoped to the context's bundleId.
///
/// Every call answers a typed [Result] instead of throwing across the
/// Keychain boundary (AGENTS.md rule 4): a missing entry is `Ok(null)`, a
/// refused Keychain call is an `Err` carrying its [AppFailure].
class MacosSecureCredentialProvider implements SecureCredentialService {
  /// The namespace this service owns in the shared Keychain.
  static const String servicePrefix = 'zuraffa-auth.credential.';

  /// The channel the Keychain operations travel over.
  final MacosAuthChannel channel;

  /// The partition context written on every save.
  final MacosAuthContext context;

  /// Whether the call uses the data-protection Keychain flavor.
  final bool dataProtection;

  const MacosSecureCredentialProvider({
    required this.channel,
    this.context = const MacosAuthContext(
      bundleId: 'unknown',
      teamId: 'unknown',
    ),
    this.dataProtection = true,
  });

  /// The declared keychain flavor travels on every call.
  Map<String, Object?> get _flavorArgs => {'dataProtection': dataProtection};

  @override
  Future<Result<String?, AppFailure>> read(String key) async {
    final result = await channel.call('secureRead', {
      'key': '$servicePrefix$key',
      ..._flavorArgs,
    });
    return result.map((payload) {
      final value = payload?['value'];
      return value is String ? value : null;
    });
  }

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    final result = await channel.call('secureWrite', {
      'key': '$servicePrefix$key',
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
      'key': '$servicePrefix$key',
      ..._flavorArgs,
    });
    if (result.isErr) return Err(result.errorOrNull!);
    return const Ok<void, AppFailure>(null);
  }
}
