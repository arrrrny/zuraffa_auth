import 'package:zuraffa_core/zuraffa_core.dart';

/// The platform contract every `zuraffa_auth` adapter implements
/// (zuraffa_core#362).
///
/// It extends [ZfaPlatformPort] so the process-wide instance is owned by a
/// [ZfaPlatformPortRegistry] instead of a hand-rolled mutable global: the
/// registry gives the family one resettable slot whose lifecycle every test
/// and profile switch can release.
abstract interface class AuthPlatformPort implements ZfaPlatformPort {
  /// Invokes [method] on the platform channel with [args].
  ///
  /// Answers a typed [Result]: a raw exception never crosses this boundary.
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  );
}

/// The process-wide platform port, created on first use.
///
/// An adapter installs itself with `register`, tests release it with
/// `resetForTesting`, and `dispose` closes the slot for good.
final ZfaPlatformPortRegistry<AuthPlatformPort> authPlatform =
    ZfaPlatformPortRegistry<AuthPlatformPort>(UnimplementedAuthPlatform.new);

/// The port in place before any adapter registers.
///
/// Every call answers a typed `platform_unimplemented` failure instead of
/// throwing, so an app that forgot to register an adapter sees a diagnosable
/// [AppFailure], not a crash.
final class UnimplementedAuthPlatform implements AuthPlatformPort {
  /// Creates the placeholder port.
  const UnimplementedAuthPlatform();

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async => Err(
    AppFailure.unexpected(
      message:
          'No zuraffa_auth platform adapter is registered: call '
          '<Adapter>AuthChannel.registerWith(...) first.',
      code: 'platform_unimplemented',
    ),
  );

  @override
  Future<void> dispose() async {}
}
