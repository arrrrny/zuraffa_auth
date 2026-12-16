import 'package:test/test.dart';
import 'package:zuraffa_auth_android/zuraffa_auth_android.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';

/// `AndroidSecureCredentialService`: the Keystore-backed credential store
/// over the injected channel seam (zuraffa_core#346).
void main() {
  late Map<String, String> stored;
  late List<String> methods;
  late AndroidSecureCredentialService credentials;

  setUp(() {
    stored = {};
    methods = [];
    credentials = AndroidSecureCredentialService(
      channel: AndroidAuthChannel(
        invoke: (method, args) async {
          methods.add(method);
          switch (method) {
            case 'secureWrite':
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
    expect(methods, [
      'secureWrite',
      'secureRead',
      'secureDelete',
      'secureRead',
    ]);
  });

  test('C2: a native error payload surfaces as a typed Err', () async {
    final failing = AndroidSecureCredentialService(
      channel: AndroidAuthChannel(
        invoke: (method, args) async => {
          'error': {'code': 'permission_denied', 'message': 'locked'},
        },
      ),
    );

    final read = await failing.read('access');

    expect(read.isErr, isTrue);
    expect(read.errorOrNull!.code, 'permission_denied');
  });

  test('C3: a thrown transport error surfaces as a typed Err', () async {
    final failing = AndroidSecureCredentialService(
      channel: AndroidAuthChannel(
        invoke: (method, args) async => throw StateError('boom'),
      ),
    );

    final write = await failing.write('access', 'secret');

    expect(write.isErr, isTrue);
  });

  test(
    'C4: the platform port exposes the credential service and registers',
    () async {
      final port = AndroidAuthPlatform(
        channel: AndroidAuthChannel(invoke: (method, args) async => null),
      );
      addTearDown(ZuraffaAuthPlatform.resetForTesting);

      expect(port.credentials, isA<AndroidSecureCredentialService>());
      AndroidAuthPlatform.registerWith(
        channel: AndroidAuthChannel(invoke: (method, args) async => null),
      );
      expect(ZuraffaAuthPlatform.instance, isA<AndroidAuthPlatform>());
    },
  );
}
