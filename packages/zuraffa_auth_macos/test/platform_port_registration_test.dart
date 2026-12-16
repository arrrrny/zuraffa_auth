import 'package:test/test.dart';
import 'package:zuraffa_auth_macos/zuraffa_auth_macos.dart';
import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';

void main() {
  test('registerWith installs the adapter as the process-wide port', () async {
    addTearDown(() => authPlatform.resetForTesting());
    MacosAuthChannel.registerWith(
      invoke: (method, args) async => {'ok': true, 'method': method},
    );
    expect(authPlatform.port, isA<MacosAuthChannel>());
    final result = await authPlatform.port.call('signIn', const {});
    expect(result.valueOrNull, {'ok': true, 'method': 'signIn'});
  });
}
