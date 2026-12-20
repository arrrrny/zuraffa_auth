/// The paired entry point for `lib/src/ios_keychain_session_store.dart`.
///
/// The adapter suite exercises the platform store; the paired path drives it.
library;

import 'ios_auth_adapter_suite.dart' as suite;

void main() => suite.storeGroups();
