import 'package:zuraffa/zuraffa.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_session/zuraffa_session.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';
import 'macos_auth_exception.dart';
import 'macos_credential_auth_provider.dart';
import 'macos_keychain_session_store.dart';

/// Registers the macOS adapter on [getIt]: the authorization provider (as
/// [AuthProvider]) and the Keychain store (as [SessionPort]) — the same
/// contracts the root `registerAuthDependencies` consumes. An injected
/// [timeout] is applied to the wired channel; [dataProtection] flavors both
/// registrations (default true — the modern data-protection keychain).
void registerMacosAuthDependencies(
  GetIt getIt, {
  MacosAuthChannel? channel,
  MacosAuthContext? context,
  Duration? timeout,
  bool? dataProtection,
}) {
  final flavor = dataProtection ?? true;
  final resolvedContext =
      context ?? const MacosAuthContext(bundleId: 'unknown', teamId: 'unknown');
  final wired = (channel == null)
      ? MacosAuthChannel(
          invoke: (_, __) => throw const MacosAuthException(
            'channel_not_wired',
            'No macOS channel was injected — pass one to '
            'registerMacosAuthDependencies.',
            recoverable: false,
          ),
        )
      : (timeout == null)
          ? channel
          : MacosAuthChannel(invoke: channel.invoke, timeout: timeout);
  getIt.registerLazySingleton<AuthProvider>(
    () => MacosCredentialAuthProvider(
      channel: wired,
      context: resolvedContext,
      dataProtection: flavor,
    ),
  );
  getIt.registerLazySingleton<SessionPort>(
    () => MacosKeychainSessionStore(
      channel: wired,
      context: resolvedContext,
      dataProtection: flavor,
    ),
  );
}
