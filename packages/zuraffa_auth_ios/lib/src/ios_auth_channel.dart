import 'dart:async';

import 'package:zuraffa_auth/zuraffa_auth.dart';

import 'ios_auth_exception.dart';

/// The injected platform-channel seam: the transport-agnostic boundary the
/// native embedder speaks (method + args in, payload map or error out).
typedef ChannelInvoke = FutureOr<Object?> Function(
  String method,
  Map<String, Object?> args,
);

/// The typed channel envelope. Every platform call goes through [call]:
/// success payloads decode to the returned map, native error payloads and
/// thrown transport failures surface as typed exceptions, and a call past
/// [timeout] surfaces as a recoverable `timeout`.
class IosAuthChannel {
  final ChannelInvoke invoke;
  final Duration timeout;

  const IosAuthChannel({
    required this.invoke,
    this.timeout = const Duration(seconds: 30),
  });

  Future<Map<String, Object?>?> call(
    String method,
    Map<String, Object?> args,
  ) async {
    Object? raw;
    try {
      raw = await Future.sync(() => invoke(method, args)).timeout(
        timeout,
        onTimeout: () => throw const IosAuthException(
          'timeout',
          'The platform call exceeded the timeout window.',
          recoverable: true,
        ),
      );
    } on IosAuthException {
      rethrow;
    } on AuthException {
      rethrow;
    } catch (e) {
      throw IosAuthException(
        'channel_error',
        'The platform call "$method" failed: $e',
        recoverable: false,
      );
    }
    if (raw == null) return null;
    if (raw is! Map) {
      throw IosAuthException(
        'malformed_response',
        'The platform call "$method" returned a non-map payload: $raw',
        recoverable: false,
      );
    }
    final result = Map<String, Object?>.from(raw);
    final error = result['error'];
    if (error is Map) throw _typedError(Map<String, Object?>.from(error));
    return result;
  }

  /// The FR-002 taxonomy: native codes land in the typed failure set with
  /// the right recoverability; unknown codes are preserved verbatim.
  static Exception _typedError(Map<String, Object?> error) {
    final code = (error['code'] as String?) ?? 'unknown';
    final message = (error['message'] as String?) ?? '';
    switch (code) {
      case 'no_credentials':
        return AuthException('invalid_credentials', message);
      case 'user_cancelled':
      case 'biometry_lockout':
      case 'timeout':
        return IosAuthException(code, message, recoverable: true);
      default:
        // keychain_unavailable and every unknown code: non-recoverable,
        // the code travels verbatim.
        return IosAuthException(code, message, recoverable: false);
    }
  }
}
