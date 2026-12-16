import 'package:test/test.dart';
import 'package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';

void main() {
  test('registerWith installs the adapter as the process-wide port', () async {
    addTearDown(() => authPlatform.resetForTesting());
    FirebaseAuthChannel.registerWith(
      invoke: (method, args) async => {'ok': true, 'method': method},
      listen: (method, args) => const Stream<Object?>.empty(),
    );
    expect(authPlatform.port, isA<FirebaseAuthChannel>());
    final result = await authPlatform.port.call('signIn', const {});
    expect(result.valueOrNull, {'ok': true, 'method': 'signIn'});
  });
}
