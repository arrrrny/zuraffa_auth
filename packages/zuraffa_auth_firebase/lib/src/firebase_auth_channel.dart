import 'dart:async';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// The Firebase channel: the shared [PlatformAuthEnvelope] machinery for the
/// request/response seam plus the typed event envelope for the
/// credential-change stream, with the Firebase taxonomy as a pure data set
/// (spec 007 FR-008).
class FirebaseAuthChannel implements FirebaseAuthGateway, AuthPlatformPort {
  final ChannelInvoke invoke;
  final ChannelListen listen;
  final Duration timeout;

  const FirebaseAuthChannel({
    required this.invoke,
    required this.listen,
    this.timeout = const Duration(seconds: 30),
  });

  @override
  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) => PlatformAuthEnvelope(
    invoke: invoke,
    provider: 'firebase',
    timeout: timeout,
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
                sink.addError(_typedEvent(Map<String, Object?>.from(error)));
                return;
              }
            } else if (event != null) {
              sink.addError(
                FirebaseAuthException(
                  'malformed_response',
                  'The "$method" event stream carried a non-map event: $event',
                ).toFailure(),
              );
              return;
            }
            sink.add(event);
          },
          handleError:
              (Object error, StackTrace stackTrace, EventSink<Object?> sink) {
                if (error is FirebaseAuthException) {
                  sink.addError(error.toFailure());
                  return;
                }
                if (error is AppFailure) {
                  sink.addError(error);
                  return;
                }
                sink.addError(
                  AppFailure.unexpected(
                    message: 'The "$method" event stream failed: $error',
                    code: 'channel_error',
                  ),
                );
              },
        ),
      );

  AppFailure _mapNativeError(String code, String message) =>
      FirebaseAuthException(code, message).toFailure();

  /// The FR-003 core mapping (`no_credentials` → `invalid_credentials`,
  /// native message preserved) evaluated before the taxonomy.
  AppFailure _typedEvent(Map<String, Object?> error) {
    final code = (error['code'] as String?) ?? 'unknown';
    final message = (error['message'] as String?) ?? '';
    return FirebaseAuthException(code, message).toFailure();
  }

  /// Installs this adapter as the process-wide [authPlatform] port.
  static void registerWith({
    required ChannelInvoke invoke,
    required ChannelListen listen,
    Duration timeout = const Duration(seconds: 30),
  }) {
    authPlatform.register(
      FirebaseAuthChannel(invoke: invoke, listen: listen, timeout: timeout),
    );
  }

  @override
  Future<void> dispose() async {}
}
