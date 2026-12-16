import 'dart:async';

import 'package:zuraffa_core/zuraffa_core.dart';

/// The injected transport seam (moved from the adapters).
typedef ChannelInvoke = FutureOr<Object?> Function(
  String method,
  Map<String, Object?> args,
);

/// The injected event seam (spec 007): the long-lived credential-change
/// stream behind an adapter's exchange flow — the current credential as the
/// first emission, then every subsequent change; `null` events are
/// signed-out.
typedef ChannelListen = Stream<Object?> Function(
  String method,
  Map<String, Object?> args,
);

/// The adapter's taxonomy hook: map a native code to a typed [AppFailure],
/// or return null to fall through to the envelope default.
typedef PlatformErrorMapper = AppFailure? Function(String code, String message);

/// Sentinel for the envelope's own timeout: converted to a typed
/// [TimeoutFailure] — never observable outside [call].
class _EnvelopeTimeout implements Exception {
  const _EnvelopeTimeout();
}

/// The shared channel envelope: every adapter platform call goes through
/// [call] — success payloads decode to the returned map, native error
/// payloads and thrown transport failures become typed [AppFailure] variants,
/// and a call past [timeout] surfaces as a typed timeout.
///
/// The answer is a [Result]: a raw exception never crosses this boundary.
class PlatformAuthEnvelope {
  final ChannelInvoke invoke;
  final Duration timeout;

  /// The adapter identity stamped into unauthenticated failures.
  final String provider;

  final PlatformErrorMapper? mapNativeError;

  const PlatformAuthEnvelope({
    required this.invoke,
    required this.provider,
    this.mapNativeError,
    this.timeout = const Duration(seconds: 30),
  });

  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    Object? raw;
    try {
      raw = await Future.sync(() => invoke(method, args)).timeout(
        timeout,
        onTimeout: () => throw const _EnvelopeTimeout(),
      );
    } on _EnvelopeTimeout {
      return Err(
        AppFailure.timeout(
          message: 'The platform call "$method" exceeded the timeout window.',
          code: 'timeout',
        ),
      );
    } on Object catch (e) {
      if (e is AppFailure) return Err(e);
      return Err(
        _classify(
          'channel_error',
          'The platform call "$method" failed: $e',
        ),
      );
    }
    if (raw == null) return const Ok<Map<String, Object?>?, AppFailure>(null);
    if (raw is! Map) {
      return Err(
        _classify(
          'malformed_response',
          'The platform call "$method" returned a non-map payload: $raw',
        ),
      );
    }
    final result = Map<String, Object?>.from(raw);
    final error = result['error'];
    if (error is Map) {
      return Err(_typedError(Map<String, Object?>.from(error)));
    }
    return Ok(result);
  }

  /// The FR-003 core mapping (`no_credentials` → `invalid_credentials`,
  /// native message preserved) evaluated before the adapter's taxonomy.
  AppFailure _typedError(Map<String, Object?> error) {
    final code = (error['code'] as String?) ?? 'unknown';
    final message = (error['message'] as String?) ?? '';
    if (code == 'no_credentials') {
      return AppFailure.unauthenticated(
        message: message,
        code: 'invalid_credentials',
        provider: provider,
      );
    }
    return _classify(code, message);
  }

  /// The deterministic native-code → [AppFailure] vocabulary.
  AppFailure _classify(String code, String message) {
    final mapped = mapNativeError?.call(code, message);
    if (mapped != null) return mapped;
    return switch (code) {
      'timeout' => AppFailure.timeout(message: message, code: code),
      'user_cancelled' => AppFailure.cancelled(message: message, code: code),
      'network_request_failed' ||
      'network_error' => AppFailure.network(message: message, code: code),
      'too_many_requests' => AppFailure.rateLimit(message: message, code: code),
      'permission_denied' ||
      'entitlement_missing' ||
      'biometry_lockout' ||
      'interaction_not_allowed' ||
      'user_auth_failed' => AppFailure.policyDenied(
        message: message,
        code: code,
      ),
      'no_credentials' ||
      'invalid_credentials' ||
      'refresh_failed' => AppFailure.unauthenticated(
        message: message,
        code: code,
        provider: provider,
      ),
      'keychain_unavailable' ||
      'api_unavailable' ||
      'crypto_failed' ||
      'secure_storage_unavailable' ||
      'invalid_policy' => AppFailure.storage(message: message, code: code),
      'channel_error' => AppFailure.unexpected(message: message, code: code),
      _ => AppFailure.unexpected(message: message, code: code),
    };
  }
}
