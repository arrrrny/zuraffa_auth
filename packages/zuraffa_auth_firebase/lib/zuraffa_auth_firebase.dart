/// Firebase adapter for `zuraffa_auth`: anonymous/Google/Apple sign-in on the
/// `AuthProvider` port and the credential stream vendure-style token
/// exchanges consume — the plugin plumbing (firebase_auth, google_sign_in,
/// sign_in_with_apple) is an implementation detail of this package.
///
/// ```dart
/// // after Firebase.initializeApp():
/// final gateway = FirebasePluginsGateway().channel;
/// final auth = AuthService(
///   providers: [
///     FirebaseAuthProvider(gateway: gateway),
///     FirebaseAuthProvider(
///       gateway: gateway, method: FirebaseSignInMethod.google),
///   ],
/// );
/// final result = await auth.signIn('firebase-google',
///     const AuthCredentials(identifier: '', secret: ''), context);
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
