import 'dart:async';

import 'package:test/test.dart';

import 'package:zuraffa_auth_platform_interface/src/platform_auth_envelope.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// The android-style taxonomy table (a pure data set — FR-004).
const _androidRecoverable = {'user_cancelled', 'api_unavailable', 'timeout'};

AppFailure _androidMapper(String code, String message) {
  if (code == 'timeout') {
    return AppFailure.timeout(message: message, code: code);
  }
  if (code == 'user_cancelled') {
    return AppFailure.cancelled(message: message, code: code);
  }
  if (_androidRecoverable.contains(code)) {
    return AppFailure.network(message: message, code: code);
  }
  return AppFailure.unexpected(message: message, code: code);
}

PlatformAuthEnvelope _envelope({
  FutureOr<Object?> Function(String, Map<String, Object?>)? handler,
  PlatformErrorMapper? mapNativeError,
  Duration timeout = const Duration(seconds: 30),
}) => PlatformAuthEnvelope(
  invoke: handler ?? (_, _) async => null,
  provider: 'android',
  timeout: timeout,
  mapNativeError: mapNativeError ?? _androidMapper,
);

void main() {
  group('U1: success decode (FR-001)', () {
    test('a success payload passes through as the returned map', () async {
      final calls = <String>[];
      final result = await _envelope(
        handler: (m, a) {
          calls.add(m);
          return {'ok': true};
        },
      ).call('ping', {});
      expect(result.valueOrNull, {'ok': true});
      expect(calls, ['ping']);
    });

    test('a null payload passes through as null', () async {
      final result = await _envelope().call('ping', {});
      expect(result.valueOrNull, isNull);
      expect(result.isOk, isTrue);
    });
  });

  group('U2: unknown native codes preserved verbatim (FR-001, FR-004)', () {
    test('a native error payload surfaces as a typed failure', () async {
      final result = await _envelope(
        handler: (m, a) => {
          'error': {'code': 'totally_new_code', 'message': 'boom'},
        },
      ).call('ping', {});
      final failure = result.errorOrNull!;
      expect(failure.code, 'totally_new_code');
      expect(failure.message, 'boom');
      expect(failure.isRetryable, isFalse);
    });
  });

  group('U3: the common no_credentials mapping (FR-003)', () {
    test(
      'no_credentials maps to the typed invalid-credentials error',
      () async {
        final result = await _envelope(
          handler: (m, a) => {
            'error': {'code': 'no_credentials', 'message': 'none left'},
          },
        ).call('ping', {});
        final failure = result.errorOrNull!;
        expect(failure.code, 'invalid_credentials');
        expect(failure.message, 'none left');
        expect(failure, isA<UnauthenticatedFailure>());
        expect((failure as UnauthenticatedFailure).provider, 'android');
      },
    );
  });

  group('U4: the adapter taxonomy is data (FR-004)', () {
    test('codes in the recoverable set map to retryable failures', () async {
      for (final code in ['user_cancelled', 'api_unavailable', 'timeout']) {
        final result = await _envelope(
          handler: (m, a) => {
            'error': {'code': code, 'message': 'x'},
          },
        ).call('ping', {});
        expect(result.errorOrNull, isA<AppFailure>());
        if (code != 'user_cancelled') {
          expect(
            result.errorOrNull!.isRetryable,
            isTrue,
            reason: 'recoverable($code)',
          );
        }
      }
    });
  });

  group('U5: transport failures wrap (FR-001)', () {
    test('a thrown non-typed failure becomes channel_error', () async {
      final result = await _envelope(
        handler: (m, a) => throw StateError('exploded'),
      ).call('ping', {});
      final failure = result.errorOrNull!;
      expect(failure.code, 'channel_error');
      expect(failure.isRetryable, isFalse);
    });

    test('a non-map payload becomes malformed_response', () async {
      final result = await _envelope(
        handler: (m, a) => 'not a map',
      ).call('ping', {});
      final failure = result.errorOrNull!;
      expect(failure.code, 'malformed_response');
      expect(failure.isRetryable, isFalse);
    });
  });

  group('U6: timeout policy (FR-001)', () {
    test('a call past the window surfaces a retryable timeout', () async {
      final result = await _envelope(
        handler: (m, a) async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return {'ok': true};
        },
        timeout: const Duration(milliseconds: 10),
      ).call('ping', {});
      final failure = result.errorOrNull!;
      expect(failure.code, 'timeout');
      expect(failure, isA<TimeoutFailure>());
      expect(failure.isRetryable, isTrue);
    });

    test('the default window is 30 seconds', () {
      expect(_envelope().timeout, const Duration(seconds: 30));
    });
  });

  group('U7: already-typed failures pass through (FR-002)', () {
    test('an AppFailure from the transport is returned unmodified', () async {
      final typed = AppFailure.unauthenticated(
        message: 'upstream',
        code: 'invalid_credentials',
        provider: 'kimi',
      );
      final result = await _envelope(
        handler: (m, a) => throw typed,
      ).call('ping', {});
      expect(result.errorOrNull, same(typed));
    });
  });

  group(
    'contract:A1: call(String, Map) -> Future<Result<Map?, AppFailure>>',
    () {
      test(
        'the declared envelope contract: never throws raw, always typed',
        () async {
          for (final variant
              in <FutureOr<Object?> Function(String, Map<String, Object?>)>[
                (m, a) => throw Exception('x'),
                (m, a) => 42,
                (m, a) => {
                  'error': {'code': 'weird', 'message': 'w'},
                },
              ]) {
            final result = await _envelope(handler: variant).call('ping', {});
            expect(result, isA<Result<Map<String, Object?>?, AppFailure>>());
            expect(result.errorOrNull, isA<AppFailure>());
          }
        },
      );
    },
  );
}
