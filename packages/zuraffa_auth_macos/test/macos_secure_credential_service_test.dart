import 'package:test/test.dart';
import 'package:zuraffa_auth_macos/zuraffa_auth_macos.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';

/// `MacosSecureCredentialService`: the data-protection Keychain credential
/// store over the injected channel seam (zuraffa_core#346).
void main() {
  late Map<String, String> stored;
  late Map<String, Object?> lastWrite;
  late MacosSecureCredentialService credentials;

  setUp(() {
    stored = {};
    lastWrite = {};
    credentials = MacosSecureCredentialService(
      context: const MacosAuthContext(
        bundleId: 'com.example.app',
        teamId: 'TEAM123',
      ),
      channel: MacosAuthChannel(
        invoke: (method, args) async {
          switch (method) {
            case 'secureWrite':
              lastWrite = args;
              stored[args['key'] as String] = args['value'] as String;
              return const {'written': true};
            case 'secureRead':
              final value = stored[args['key'] as String];
              return value == null ? null : {'value': value};
            case 'secureDelete':
              return {'deleted': stored.remove(args['key'] as String) != null};
            default:
              throw StateError('unexpected $method');
          }
        },
      ),
    );
  });

  test('C1: write, read and delete round-trip through the channel', () async {
    expect((await credentials.write('access', 'secret-1')).isOk, isTrue);
    expect((await credentials.read('access')).valueOrNull, 'secret-1');
    expect((await credentials.delete('access')).isOk, isTrue);
    expect((await credentials.read('access')).valueOrNull, isNull);
  });

  test('C2: a write is partition-scoped to the app bundle', () async {
    await credentials.write('access', 'secret-1');
    expect(lastWrite['partitions'], ['com.example.app']);
    expect(lastWrite['dataProtection'], isTrue);
  });

  test('C3: a native error payload surfaces as a typed Err', () async {
    final failing = MacosSecureCredentialService(
      context: const MacosAuthContext(
        bundleId: 'com.example.app',
        teamId: 'TEAM123',
      ),
      channel: MacosAuthChannel(
        invoke: (method, args) async => {
          'error': {'code': 'permission_denied', 'message': 'locked'},
        },
      ),
    );

    final read = await failing.read('access');

    expect(read.isErr, isTrue);
    expect(read.errorOrNull!.code, 'permission_denied');
  });

  test(
    'C4: the platform port exposes the credential service and registers',
    () async {
      final port = MacosAuthPlatform(
        channel: MacosAuthChannel(invoke: (method, args) async => null),
      );
      addTearDown(ZuraffaAuthPlatform.resetForTesting);

      expect(port.credentials, isA<MacosSecureCredentialService>());
      MacosAuthPlatform.registerWith(
        channel: MacosAuthChannel(invoke: (method, args) async => null),
      );
      expect(ZuraffaAuthPlatform.instance, isA<MacosAuthPlatform>());
    },
  );
}
