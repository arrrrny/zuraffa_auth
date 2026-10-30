import 'dart:async';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_platform/zuraffa_auth_platform.dart';

/// The Firebase channel: the shared [PlatformAuthEnvelope] machinery for the
/// request/response seam plus the typed event envelope for the
/// credential-change stream, with the Firebase taxonomy as a pure data set
/// (spec 007 FR-008).
class FirebaseAuthChannel implements FirebaseAuthGateway {
  /// Native/protocol codes that map recoverable; everything else — including
  /// provider-specific codes — is non-recoverable, preserved verbatim.
  /// `no_credentials` maps in the core to `invalid_credentials`.
  static const Set<String> recoverableCodes = {
    'user_cancelled',
    'network_request_failed',
    'too_many_requests',
  };

  final ChannelInvoke invoke;
  final ChannelListen listen;
  final Duration timeout;

  const FirebaseAuthChannel({
    required this.invoke,
    required this.listen,
    this.timeout = const Duration(seconds: 30),
  });

  @override
  Future<Map<String, Object?>?> call(
    String method,
    Map<String, Object?> args,
  ) => PlatformAuthEnvelope(
    invoke: invoke,
    timeout: timeout,
    onTyped: _typed,
    mapNativeError: _mapNativeError,
  ).call(method, args);

  @override
  Stream<Object?> events(String method, Map<String, Object?> args) =>
      listen(method, args).transform(
        StreamTransformer.fromHandlers(
          handleData: (Object? event, EventSink<Object?> sink) {
            if (event is Map) {
              final error = event['error'];
              if (error is Map) {
                sink.addError(
                  _typedEvent(method, Map<String, Object?>.from(error)),
                );
                return;
              }
            } else if (event != null) {
              sink.addError(
                _typed(
                  'malformed_response',
                  'The "$method" event stream carried a non-map event: $event',
                  recoverable: false,
                ),
              );
              return;
            }
            sink.add(event);
          },
          handleError:
              (Object error, StackTrace stackTrace, EventSink<Object?> sink) {
                if (error is FirebaseAuthException || error is AuthException) {
                  sink.addError(error);
                  return;
                }
                sink.addError(
                  _typed(
                    'channel_error',
                    'The "$method" event stream failed: $error',
                    recoverable: false,
                  ),
                );
              },
        ),
      );

  Exception _mapNativeError(String code, String message) =>
      _typed(code, message, recoverable: recoverableCodes.contains(code));

  /// The FR-003 core mapping (`no_credentials` → `invalid_credentials`,
  /// native message preserved) evaluated before the taxonomy.
  Exception _typedEvent(String method, Map<String, Object?> error) {
    final code = (error['code'] as String?) ?? 'unknown';
    final message = (error['message'] as String?) ?? '';
    if (code == 'no_credentials') {
      return AuthException('invalid_credentials', message);
    }
    return _typed(code, message, recoverable: recoverableCodes.contains(code));
  }

  static FirebaseAuthException _typed(
    String code,
    String message, {
    required bool recoverable,
  }) => FirebaseAuthException(code, message, recoverable: recoverable);
}
