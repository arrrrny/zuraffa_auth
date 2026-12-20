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

/// Token verification over the registered [AuthPlatformPort].
///
/// The adapter answers the `verifyToken` channel call with a payload carrying
/// a boolean `valid` field. This extension keeps the decode typed: a payload
/// without that field is a boundary failure, never a raw cast error.
extension AuthPlatformVerifyToken on AuthPlatformPort {
  /// Proves [token] against the platform's credential verifier.
  ///
  /// Answers `true` when the platform confirms the token, `false` when it
  /// rejects it, and a typed [AppFailure] when the adapter fails or answers a
  /// malformed payload.
  Future<Result<bool, AppFailure>> verifyToken(String token) async {
    final result = await call('verifyToken', <String, Object?>{'token': token});
    return result.fold((payload) {
      final valid = payload?['valid'];
      if (valid is bool) return Ok<bool, AppFailure>(valid);
      return Err(
        AppFailure.boundaryViolation(
          message:
              'The platform verifyToken answer carries no boolean valid '
              'field.',
          violations: const [],
          code: 'auth_platform_malformed',
        ),
      );
    }, (failure) => Err<bool, AppFailure>(failure));
  }
}
