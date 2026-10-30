/// Firebase adapter for `zuraffa_auth`: anonymous/Google/Apple sign-in on the
/// `AuthProvider` port and the credential stream vendure-style token
/// exchanges consume — the plugin plumbing (firebase_auth, google_sign_in,
/// sign_in_with_apple) is an implementation detail of this package.
///
/// ```dart
/// // after Firebase.initializeApp():
/// registerFirebaseAuthDependencies(
///   getIt,
///   gateway: FirebasePluginsGateway().channel,
/// );
/// registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>());
/// final auth = getIt<AuthService>();
/// await auth.signIn('firebase-google',
///     const AuthCredentials(identifier: '', secret: ''));
/// ```
library;

export 'package:zuraffa_auth/zuraffa_auth.dart'
    show
        CredentialStreamProvider,
        FirebaseAuthGateway,
        FirebaseAuthProvider,
        FirebaseAuthException,
        FirebaseSignInMethod;

export 'src/firebase_auth_channel.dart';
export 'src/firebase_plugins_gateway.dart';
export 'src/register.dart';
