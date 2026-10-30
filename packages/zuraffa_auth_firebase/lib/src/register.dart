import 'package:zuraffa/zuraffa.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';

/// Registers the Firebase adapter on [getIt]: the three method instances —
/// `firebase-anonymous`, `firebase-google`, `firebase-apple` — sharing one
/// [FirebaseAuthGateway] (as `List<AuthProvider>` for the root composition,
/// plus each by name). No provider is usable until a gateway is passed:
///
/// ```dart
/// registerFirebaseAuthDependencies(
///   getIt,
///   gateway: FirebasePluginsGateway().channel, // after Firebase.initializeApp()
/// );
/// registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>());
/// ```
void registerFirebaseAuthDependencies(
  GetIt getIt, {
  FirebaseAuthGateway? gateway,
}) {
  final wired = gateway ?? _UnwiredFirebaseGateway();
  final providers = [
    FirebaseAuthProvider(gateway: wired),
    FirebaseAuthProvider(gateway: wired, method: FirebaseSignInMethod.google),
    FirebaseAuthProvider(gateway: wired, method: FirebaseSignInMethod.apple),
  ];
  getIt.registerLazySingleton<List<AuthProvider>>(() => providers);
  for (final provider in providers) {
    getIt.registerLazySingleton<FirebaseAuthProvider>(
      () => provider,
      instanceName: provider.id,
    );
  }
}

/// The family's unwired default: every call fails typed until a real
/// gateway is injected (mirrors the sibling adapters' `channel_not_wired`).
class _UnwiredFirebaseGateway implements FirebaseAuthGateway {
  static const _error = FirebaseAuthException(
    'channel_not_wired',
    'No Firebase gateway was injected — pass one to '
        'registerFirebaseAuthDependencies.',
    recoverable: false,
  );

  @override
  Future<Map<String, Object?>?> call(
    String method,
    Map<String, Object?> args,
  ) async => throw _error;

  @override
  Stream<Object?> events(String method, Map<String, Object?> args) =>
      Stream<Object?>.error(_error);
}
