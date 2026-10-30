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

  /// Whether the failure is expected and retryable (cancellation, network,
  /// rate-limit, timeout).
  final bool recoverable;

  const FirebaseAuthException(
    this.code,
    this.message, {
    required this.recoverable,
  });

  @override
  String toString() =>
      'FirebaseAuthException($code, recoverable: $recoverable): $message';
}
