import 'package:zuraffa_core/zuraffa_core.dart';

/// The Firebase adapter's typed failure: every channel/transport failure
/// surfaces as this, never a raw plugin exception.
class FirebaseAuthException implements Exception {
  /// Machine-readable protocol code — `user_cancelled`,
  /// `network_request_failed`, `too_many_requests`, `timeout`,
  /// `malformed_response`, `channel_error`, `channel_not_wired`, or a
  /// provider-specific code preserved verbatim.
  final String code;

  /// Human-readable description.
  final String message;

  const FirebaseAuthException(this.code, this.message);

  /// Normalizes this protocol failure into the typed [AppFailure] vocabulary.
  AppFailure toFailure({String provider = 'firebase'}) => switch (code) {
    'timeout' => AppFailure.timeout(message: message, code: code),
    'user_cancelled' => AppFailure.cancelled(message: message, code: code),
    'network_request_failed' ||
    'channel_error' => AppFailure.network(message: message, code: code),
    'too_many_requests' => AppFailure.rateLimit(message: message, code: code),
    'no_credentials' ||
    'invalid_credentials' => AppFailure.unauthenticated(
      message: message,
      code: 'invalid_credentials',
      provider: provider,
    ),
    'refresh_failed' => AppFailure.unauthenticated(
      message: message,
      code: code,
      provider: provider,
    ),
    _ => AppFailure.unexpected(message: message, code: code),
  };

  @override
  String toString() => 'FirebaseAuthException($code): $message';
}
