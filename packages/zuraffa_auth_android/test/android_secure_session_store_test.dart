/// The paired entry point for `lib/src/android_secure_session_store.dart`.
///
/// The adapter suite exercises the platform store; the paired path drives it.
library;

import 'android_auth_adapter_suite.dart' as suite;

void main() => suite.storeGroups();
