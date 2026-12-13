import 'dart:async';

import 'package:zuraffa_core/zuraffa_core.dart';

/// The Firebase sign-in method a [FirebaseAuthProvider] instance dispatches.
enum FirebaseSignInMethod {
  /// Firebase anonymous auth (no user interaction).
  anonymous,

  /// Google sign-in (google_sign_in behind the gateway).
  google,

  /// Apple authorization (sign_in_with_apple behind the gateway).
  apple,
}

/// The injected Firebase seam — the provider's only view of the Firebase
/// runtime (spec 007 FR-007). Method/error protocol is documented in the
/// federated `zuraffa_auth_firebase` package's README; the in-memory test
/// double implements it, so every provider behavior is testable without a
/// live Firebase project.
abstract class FirebaseAuthGateway {
  /// Request/response seam: `signInAnonymously`, `signInWithGoogle`,
  /// `signInWithApple`, `refreshToken`, `signOut`. Success payloads are an
  /// [Ok] carrying the decoded map; a transport or protocol failure is an
  /// [Err] carrying the typed [AppFailure].
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  );

  /// The credential-change event seam: `credentialChanges` — the current
  /// credential as the first emission, then every subsequent change; a
  /// `null` event is signed-out. Stream errors are typed [AppFailure].
  Stream<Object?> events(String method, Map<String, Object?> args);
}
