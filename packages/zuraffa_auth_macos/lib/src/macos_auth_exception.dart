/// The typed native failure.
class MacosAuthException implements Exception {
  final String code;
  final String message;
  final bool recoverable;

  const MacosAuthException(this.code, this.message, {required this.recoverable});

  @override
  String toString() => 'MacosAuthException($code, recoverable: $recoverable): $message';
}
