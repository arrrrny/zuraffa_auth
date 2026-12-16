import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// The platform contract every `zuraffa_auth` OS implementation extends
/// (zuraffa_core#362).
///
/// It is two things at once:
///
/// - a verified [PlatformInterface]: an implementation must **extend** this
///   class (the private token proves it), never merely implement its shape;
/// - the kernel's [ZfaPlatformPort] lifecycle: one idempotent [dispose].
///
/// The registered implementation lives in a [ZfaPlatformPortRegistry] instead
/// of a hand-rolled mutable global, so a test or a profile switch can
/// [resetForTesting] it and the registry guarantees the released port is
/// disposed exactly once.
///
/// ```dart
/// final ZfaPlatformPortRegistry<ZuraffaAuthPlatform> _auth =
///     ZfaPlatformPortRegistry<ZuraffaAuthPlatform>(
///       _UnimplementedZuraffaAuthPlatform.new,
///     );
/// ```
abstract class ZuraffaAuthPlatform extends PlatformInterface
    implements ZfaPlatformPort {
  ZuraffaAuthPlatform() : super(token: _token);

  static final Object _token = Object();

  static final ZfaPlatformPortRegistry<ZuraffaAuthPlatform> _registry =
      ZfaPlatformPortRegistry<ZuraffaAuthPlatform>(
        _UnimplementedZuraffaAuthPlatform.new,
      );

  /// The registered implementation, created on first read.
  static ZuraffaAuthPlatform get instance => _registry.port;

  /// Registers [instance] after proving it extends this contract.
  static set instance(ZuraffaAuthPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _registry.register(instance);
  }

  /// Disposes the registered implementation and forgets it, so the next
  /// [instance] read starts from the unimplemented default.
  static Future<void> resetForTesting() => _registry.resetForTesting();

  /// The protected credential store this platform backs
  /// ([SecureCredentialService]): macOS / iOS Keychain, Android Keystore.
  SecureCredentialService get credentials;

  /// Dispatches one platform call; an implementation overrides it.
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    throw UnimplementedError('$method has not been implemented.');
  }

  /// Releases every resource this platform holds. Idempotent, never throws.
  @override
  Future<void> dispose() async {}
}

class _UnimplementedZuraffaAuthPlatform extends ZuraffaAuthPlatform {
  @override
  SecureCredentialService get credentials =>
      throw UnimplementedError('No zuraffa_auth platform is registered.');
}
