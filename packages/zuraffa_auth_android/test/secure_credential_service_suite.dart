import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_auth_android/zuraffa_auth_android.dart';

AndroidAuthChannel _channel(
  FutureOr<Object?> Function(String method, Map<String, Object?> args) invoke,
) => AndroidAuthChannel(invoke: invoke);

void main() {
  group('AndroidSecureCredentialProvider (Keystore-backed)', () {
    late List<Map<String, Object?>> calls;
    late AndroidSecureCredentialProvider service;

    setUp(() {
      calls = [];
      service = AndroidSecureCredentialProvider(
        channel: _channel((method, args) {
          calls.add({'method': method, ...args});
          return {'ok': true};
        }),
      );
    });

    test('write stores the secret under the namespaced key', () async {
      final result = await service.write('api-key', 's3cret');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureWrite',
        'key': 'auth-credential:api-key',
        'value': 's3cret',
      });
    });

    test('read answers the stored secret', () async {
      service = AndroidSecureCredentialProvider(
        channel: _channel((method, args) => {'value': 's3cret'}),
      );

      expect((await service.read('api-key')).valueOrNull, 's3cret');
    });

    test('read answers null for an absent key', () async {
      service = AndroidSecureCredentialProvider(
        channel: _channel((method, args) => <String, Object?>{}),
      );

      final result = await service.read('api-key');
      expect(result.isOk, isTrue);
      expect(result.errorOrNull, isNull);
    });

    test('delete sends the namespaced key', () async {
      final result = await service.delete('api-key');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureDelete',
        'key': 'auth-credential:api-key',
      });
    });

    test('a native failure is surfaced as its typed failure', () async {
      service = AndroidSecureCredentialProvider(
        channel: _channel(
          (method, args) => {
            'error': {'code': 'crypto_failed', 'message': 'keystore refused'},
          },
        ),
      );

      final result = await service.read('api-key');
      expect(result.errorOrNull?.code, 'crypto_failed');
    });

    test('a channel transport failure is surfaced, never thrown', () async {
      service = AndroidSecureCredentialProvider(
        channel: _channel((method, args) => throw StateError('channel down')),
      );

      final result = await service.write('api-key', 's3cret');
      expect(result.errorOrNull?.code, 'channel_error');
    });
  });
}
