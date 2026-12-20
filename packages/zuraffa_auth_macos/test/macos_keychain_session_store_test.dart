/// The paired entry point for `lib/src/macos_keychain_session_store.dart`.
///
/// The adapter suite exercises the platform store; the paired path drives it.
library;

import 'macos_auth_adapter_suite.dart' as suite;

void main() => suite.storeGroups();
