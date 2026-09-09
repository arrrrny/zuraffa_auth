/// The typed native failure.
class IosAuthException implements Exception {
  final String code;
  final String message;
  final bool recoverable;

  const IosAuthException(this.code, this.message, {required this.recoverable});

  @override
  String toString() => 'IosAuthException($code, recoverable: $recoverable): $message';
}
