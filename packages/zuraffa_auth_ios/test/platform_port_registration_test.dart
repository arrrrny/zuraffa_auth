import 'package:test/test.dart';
import 'package:zuraffa_auth_ios/zuraffa_auth_ios.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';

void main() {
  test('registerWith installs the adapter as the process-wide port', () async {
    addTearDown(() => authPlatform.resetForTesting());
    IosAuthChannel.registerWith(
      invoke: (method, args) async => {'ok': true, 'method': method},
    );
    expect(authPlatform.port, isA<IosAuthChannel>());
    final result = await authPlatform.port.call('signIn', const {});
    expect(result.valueOrNull, {'ok': true, 'method': 'signIn'});
  });
}
