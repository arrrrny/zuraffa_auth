import 'package:zuraffa/zuraffa.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_session/zuraffa_session.dart';

import 'android_auth_channel.dart';
import 'android_auth_context.dart';
import 'android_auth_exception.dart';
import 'android_credential_auth_provider.dart';
import 'android_secure_session_store.dart';

/// Registers the Android adapter on [getIt]: the credential provider (as
/// [AuthProvider]) and the secure store (as [SessionPort]) — the same
/// contracts the root `registerAuthDependencies` consumes.
void registerAndroidAuthDependencies(
  GetIt getIt, {
  AndroidAuthChannel? channel,
  AndroidAuthContext? context,
  Duration? timeout,
}) {
  final wired = (channel == null)
      ? AndroidAuthChannel(
          invoke: (_, __) => throw const AndroidAuthException(
            'channel_not_wired',
            'No Android channel was injected — pass one to '
            'registerAndroidAuthDependencies.',
            recoverable: false,
          ),
        )
      : (timeout == null)
          ? channel
          : AndroidAuthChannel(invoke: channel.invoke, timeout: timeout);
  getIt.registerLazySingleton<AuthProvider>(
    () => AndroidCredentialAuthProvider(
      channel: wired,
      context: context ?? const AndroidAuthContext(
        packageName: 'unknown',
        signatureHash: 'unknown',
      ),
    ),
  );
  getIt.registerLazySingleton<SessionPort>(
    () => AndroidSecureSessionStore(channel: wired),
  );
}
