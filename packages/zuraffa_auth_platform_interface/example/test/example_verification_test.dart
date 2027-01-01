import 'package:test/test.dart';

import '../bin/zuraffa_auth_platform_interface_example.dart' as example;

void main() {
  test('example self-verifies its primary symbols', () async {
    // The example's main() runs its REQ-07 verification over a fake
    // platform port and throws StateError on the first failed assertion;
    // completing means every check passed.
    await example.main();
  });
}
