/// The paired entry point for `lib/src/auth_module.dart`.
///
/// The module's lifecycle tests live in the service suite (composition-root
/// group); the paired path drives them.
library;

import 'auth_service_suite_test.dart' as suite;

void main() => suite.main();
