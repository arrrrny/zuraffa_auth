import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_auth_ios/zuraffa_auth_ios.dart';

IosAuthChannel _channel(
  FutureOr<Object?> Function(String method, Map<String, Object?> args) invoke,
) => IosAuthChannel(invoke: invoke);

void main() {
  group('IosSecureCredentialProvider (Keychain-backed)', () {
    late List<Map<String, Object?>> calls;
    late IosSecureCredentialProvider service;

    setUp(() {
      calls = [];
      service = IosSecureCredentialProvider(
        channel: _channel((method, args) {
          calls.add({'method': method, ...args});
          return {'ok': true};
        }),
      );
    });

    test('write stores the secret with the declared accessibility', () async {
      final result = await service.write('api-key', 's3cret');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureWrite',
        'key': 'zuraffa-auth.credential.api-key',
        'value': 's3cret',
        'accessibility': 'afterFirstUnlock',
      });
    });

    test('read answers the stored secret', () async {
      service = IosSecureCredentialProvider(
        channel: _channel((method, args) => {'value': 's3cret'}),
      );

      expect((await service.read('api-key')).valueOrNull, 's3cret');
    });

    test('read answers null for an absent key', () async {
      service = IosSecureCredentialProvider(
        channel: _channel((method, args) => <String, Object?>{}),
      );

      final result = await service.read('api-key');
      expect(result.valueOrNull, isNull);
      expect(result.errorOrNull, isNull);
    });

    test('delete sends the namespaced key', () async {
      final result = await service.delete('api-key');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureDelete',
        'key': 'zuraffa-auth.credential.api-key',
      });
    });

    test('an unknown accessibility policy is a typed invalid_policy', () async {
      service = IosSecureCredentialProvider(
        channel: _channel((method, args) => {'ok': true}),
        policy: const IosKeychainPolicy.custom('bogus'),
      );

      final result = await service.write('api-key', 's3cret');
      expect(result.errorOrNull?.code, 'invalid_policy');
      expect(calls, isEmpty);
    });

    test('a native failure is surfaced as its typed failure', () async {
      service = IosSecureCredentialProvider(
        channel: _channel(
          (method, args) => {
            'error': {'code': 'keychain_unavailable', 'message': 'no keychain'},
          },
        ),
      );

      final result = await service.read('api-key');
      expect(result.errorOrNull?.code, 'keychain_unavailable');
    });
  });
}
