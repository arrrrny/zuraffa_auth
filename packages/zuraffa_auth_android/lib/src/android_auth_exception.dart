/// The typed native failure.
class AndroidAuthException implements Exception {
  final String code;
  final String message;
  final bool recoverable;

  const AndroidAuthException(
    this.code,
    this.message, {
    required this.recoverable,
  });

  @override
  String toString() =>
      'AndroidAuthException($code, recoverable: $recoverable): $message';
}
