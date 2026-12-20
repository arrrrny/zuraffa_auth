/// The paired entry point for `lib/src/auth_module.dart`.
///
/// The module's lifecycle tests live in the shared suite library's
/// composition-root group; this path drives only that group, so the suite is
/// not re-run whole from here.
library;

import 'auth_service_suite.dart' as suite;

void main() => suite.moduleGroups();
