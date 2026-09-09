import 'package:zuraffa/zuraffa.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_session/zuraffa_session.dart';

import 'ios_auth_channel.dart';
import 'ios_auth_context.dart';
import 'ios_auth_exception.dart';
import 'ios_credential_auth_provider.dart';
import 'ios_keychain_policy.dart';
import 'ios_keychain_session_store.dart';

/// Registers the iOS adapter on [getIt]: the authorization provider (as
/// [AuthProvider]) and the Keychain store (as [SessionPort]) — the same
/// contracts the root `registerAuthDependencies` consumes. An injected
/// [timeout] is applied to the wired channel (a policy-carrying store is
/// registered when [policy] is given).
void registerIosAuthDependencies(
  GetIt getIt, {
  IosAuthChannel? channel,
  IosAuthContext? context,
  Duration? timeout,
  IosKeychainPolicy? policy,
}) {
  final wired = (channel == null)
      ? IosAuthChannel(
          invoke: (_, __) => throw const IosAuthException(
            'channel_not_wired',
            'No iOS channel was injected — pass one to '
            'registerIosAuthDependencies.',
            recoverable: false,
          ),
        )
      : (timeout == null)
          ? channel
          : IosAuthChannel(invoke: channel.invoke, timeout: timeout);
  getIt.registerLazySingleton<AuthProvider>(
    () => IosCredentialAuthProvider(
      channel: wired,
      context: context ??
          const IosAuthContext(bundleId: 'unknown', teamId: 'unknown'),
    ),
  );
  getIt.registerLazySingleton<SessionPort>(
    () => IosKeychainSessionStore(
      channel: wired,
      policy: policy ?? const IosKeychainPolicy.afterFirstUnlock(),
    ),
  );
}
