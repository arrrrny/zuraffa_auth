import 'package:zuraffa_core/zuraffa_core.dart';

/// The typed native failure.
class MacosAuthException implements Exception {
  final String code;
  final String message;
  final bool recoverable;

  const MacosAuthException(
    this.code,
    this.message, {
    required this.recoverable,
  });

  /// Normalizes this native failure into the typed [AppFailure] vocabulary.
  AppFailure toFailure() {
    if (code == 'timeout') {
      return AppFailure.timeout(message: message, code: code);
    }
    if (code == 'user_cancelled') {
      return AppFailure.cancelled(message: message, code: code);
    }
    if (code == 'entitlement_missing' ||
        code == 'interaction_not_allowed' ||
        code == 'keychain_unavailable') {
      return AppFailure.policyDenied(message: message, code: code);
    }
    if (recoverable) {
      return AppFailure.network(message: message, code: code);
    }
    return AppFailure.unexpected(message: message, code: code);
  }

  @override
  String toString() =>
      'MacosAuthException($code, recoverable: $recoverable): $message';
}
