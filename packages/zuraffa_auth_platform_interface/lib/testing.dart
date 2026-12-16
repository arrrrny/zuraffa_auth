import 'package:zuraffa_core/zuraffa_core.dart';

import 'zuraffa_auth_platform_interface.dart';

/// An in-memory [SecureCredentialService] for tests and pure-Dart hosts.
final class MemorySecureCredentialService implements SecureCredentialService {
  final Map<String, String> secrets = <String, String>{};

  @override
  Future<Result<String?, AppFailure>> read(String key) async =>
      Ok<String?, AppFailure>(secrets[key]);

  @override
  Future<Result<void, AppFailure>> write(String key, String secret) async {
    secrets[key] = secret;
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<Result<void, AppFailure>> delete(String key) async {
    secrets.remove(key);
    return const Ok<void, AppFailure>(null);
  }
}

/// A [ZuraffaAuthPlatform] that records its calls instead of reaching a
/// native embedder.
final class FakeZuraffaAuthPlatform extends ZuraffaAuthPlatform {
  FakeZuraffaAuthPlatform({SecureCredentialService? credentials})
    : _credentials = credentials ?? MemorySecureCredentialService();

  final SecureCredentialService _credentials;

  /// Every method name [call] received, in order.
  final List<String> invocations = <String>[];

  @override
  SecureCredentialService get credentials => _credentials;

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    invocations.add(method);
    return const Ok<Map<String, Object?>?, AppFailure>(null);
  }
}
