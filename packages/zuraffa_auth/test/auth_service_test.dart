/// The paired entry point for `lib/src/auth_service.dart`.
///
/// The branch TDD audit pairs `lib/[src/]x.dart` with `test/x_test.dart`;
/// this package's service suite is the test that owns the service, so the
/// paired path drives it.
library;

import 'auth_service_suite.dart' as suite;

void main() => suite.serviceGroups();
