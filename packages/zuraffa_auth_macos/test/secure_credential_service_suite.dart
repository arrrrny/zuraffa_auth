import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_auth_macos/zuraffa_auth_macos.dart';

MacosAuthChannel _channel(
  FutureOr<Object?> Function(String method, Map<String, Object?> args) invoke,
) => MacosAuthChannel(invoke: invoke);

void main() {
  group('MacosSecureCredentialProvider (data-protection Keychain)', () {
    late List<Map<String, Object?>> calls;
    late MacosSecureCredentialProvider service;

    setUp(() {
      calls = [];
      service = MacosSecureCredentialProvider(
        channel: _channel((method, args) {
          calls.add({'method': method, ...args});
          return {'ok': true};
        }),
        context: const MacosAuthContext(
          bundleId: 'com.example.app',
          teamId: 'TEAM123',
        ),
      );
    });

    test('write stores the secret partition-scoped in the keychain', () async {
      final result = await service.write('api-key', 's3cret');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureWrite',
        'key': 'zuraffa-auth.credential.api-key',
        'value': 's3cret',
        'dataProtection': true,
        'partitions': ['com.example.app'],
      });
    });

    test('read carries the keychain flavor', () async {
      service = MacosSecureCredentialProvider(
        channel: _channel((method, args) {
          calls.add({'method': method, ...args});
          return {'value': 's3cret'};
        }),
      );

      expect((await service.read('api-key')).valueOrNull, 's3cret');
      expect(calls.single, {
        'method': 'secureRead',
        'key': 'zuraffa-auth.credential.api-key',
        'dataProtection': true,
      });
    });

    test('read answers null for an absent key', () async {
      service = MacosSecureCredentialProvider(
        channel: _channel((method, args) => <String, Object?>{}),
      );

      final result = await service.read('api-key');
      expect(result.valueOrNull, isNull);
      expect(result.errorOrNull, isNull);
    });

    test('delete sends the namespaced key with the flavor', () async {
      final result = await service.delete('api-key');

      expect(result.isOk, isTrue);
      expect(calls.single, {
        'method': 'secureDelete',
        'key': 'zuraffa-auth.credential.api-key',
        'dataProtection': true,
      });
    });

    test('a native failure is surfaced as its typed failure', () async {
      service = MacosSecureCredentialProvider(
        channel: _channel(
          (method, args) => {
            'error': {
              'code': 'entitlement_missing',
              'message': 'no keychain-access-groups',
            },
          },
        ),
      );

      final result = await service.read('api-key');
      expect(result.errorOrNull?.code, 'entitlement_missing');
    });
  });
}
