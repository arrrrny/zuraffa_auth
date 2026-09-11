import 'dart:async';

import 'package:test/test.dart';

import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_auth_platform/src/platform_auth_envelope.dart';

/// The adapter-shaped exception factory used across these tests: proves the
/// machinery always constructs the CALLER's own type (FR-002).
class _FakeAdapterException implements Exception {
  final String code;
  final String message;
  final bool recoverable;

  const _FakeAdapterException(this.code, this.message, {required this.recoverable});

  @override
  String toString() => '_FakeAdapterException($code, recoverable: $recoverable): $message';
}

/// The android-style taxonomy table (a pure data set — FR-004).
const _androidRecoverable = {'user_cancelled', 'api_unavailable', 'timeout'};

Exception _androidMapper(String code, String message) => _FakeAdapterException(
      code,
      message,
      recoverable: _androidRecoverable.contains(code),
    );

PlatformAuthEnvelope _envelope({
  FutureOr<Object?> Function(String, Map<String, Object?>)? handler,
  PlatformErrorMapper? mapNativeError,
  Duration timeout = const Duration(seconds: 30),
}) =>
    PlatformAuthEnvelope(
      invoke: handler ?? (_, __) async => null,
      timeout: timeout,
      onTyped: _FakeAdapterException.new,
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
      expect(result, {'ok': true});
      expect(calls, ['ping']);
    });

    test('a null payload passes through as null', () async {
      expect(await _envelope().call('ping', {}), isNull);
    });
  });

  group('U2: unknown native codes preserved verbatim (FR-001, FR-004)', () {
    test('a native error payload surfaces as the adapter type, non-recoverable',
        () async {
      await expectLater(
        _envelope(
          handler: (m, a) => {
            'error': {'code': 'totally_new_code', 'message': 'boom'},
          },
        ).call('ping', {}),
        throwsA(isA<_FakeAdapterException>()
            .having((e) => e.code, 'code', 'totally_new_code')
            .having((e) => e.message, 'message', 'boom')
            .having((e) => e.recoverable, 'recoverable', isFalse)),
      );
    });
  });

  group('U3: the common no_credentials mapping (FR-003)', () {
    test('no_credentials maps to the typed invalid-credentials error',
        () async {
      await expectLater(
        _envelope(
          handler: (m, a) => {
            'error': {'code': 'no_credentials', 'message': 'none left'},
          },
        ).call('ping', {}),
        throwsA(isA<AuthException>()
            .having((e) => e.code, 'code', 'invalid_credentials')
            .having((e) => e.message, 'message', 'none left')),
      );
    });
  });

  group('U4: the adapter taxonomy is data (FR-004)', () {
    test('codes in the recoverable set map recoverable: true', () async {
      for (final code in ['user_cancelled', 'api_unavailable', 'timeout']) {
        await expectLater(
          _envelope(
            handler: (m, a) => {
              'error': {'code': code, 'message': 'x'},
            },
          ).call('ping', {}),
          throwsA(isA<_FakeAdapterException>()
              .having((e) => e.recoverable, 'recoverable($code)', isTrue)),
        );
      }
    });
  });

  group('U5: transport failures wrap (FR-001)', () {
    test('a thrown non-typed failure becomes channel_error, non-recoverable',
        () async {
      await expectLater(
        _envelope(handler: (m, a) => throw StateError('exploded'))
            .call('ping', {}),
        throwsA(isA<_FakeAdapterException>()
            .having((e) => e.code, 'code', 'channel_error')
            .having((e) => e.recoverable, 'recoverable', isFalse)),
      );
    });

    test('a non-map payload becomes malformed_response, non-recoverable',
        () async {
      await expectLater(
        _envelope(handler: (m, a) => 'not a map').call('ping', {}),
        throwsA(isA<_FakeAdapterException>()
            .having((e) => e.code, 'code', 'malformed_response')
            .having((e) => e.recoverable, 'recoverable', isFalse)),
      );
    });
  });

  group('U6: timeout policy (FR-001)', () {
    test('a call past the window surfaces recoverable timeout', () async {
      await expectLater(
        _envelope(
          handler: (m, a) async {
            await Future<void>.delayed(const Duration(milliseconds: 80));
            return {'ok': true};
          },
          timeout: const Duration(milliseconds: 10),
        ).call('ping', {}),
        throwsA(isA<_FakeAdapterException>()
            .having((e) => e.code, 'code', 'timeout')
            .having((e) => e.recoverable, 'recoverable', isTrue)),
      );
    });

    test('the default window is 30 seconds', () {
      expect(_envelope().timeout, const Duration(seconds: 30));
    });
  });

  group('U7: already-typed failures pass through (FR-002)', () {
    test('an AuthException from the transport is rethrown unmodified',
        () async {
      await expectLater(
        _envelope(
          handler: (m, a) =>
              throw AuthException('invalid_credentials', 'upstream'),
        ).call('ping', {}),
        throwsA(isA<AuthException>()
            .having((e) => e.message, 'message', 'upstream')),
      );
    });
  });

  group('contract:A1: call(String, Map) -> Future<Map?>', () {
    test('the declared envelope contract: never throws raw, always typed',
        () async {
      for (final variant in <FutureOr<Object?> Function(String, Map<String, Object?>)>[
        (m, a) => throw Exception('x'),
        (m, a) => 42,
        (m, a) => {
              'error': {'code': 'weird', 'message': 'w'},
            },
      ]) {
        await expectLater(
          _envelope(handler: variant).call('ping', {}),
          throwsA(isA<Exception>()),
        );
      }
    });
  });
}
