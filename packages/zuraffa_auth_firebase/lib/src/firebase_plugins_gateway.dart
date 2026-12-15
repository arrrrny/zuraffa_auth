import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'firebase_auth_channel.dart';

/// The plugin-wired gateway: the ONLY place in the family that touches
/// firebase_auth, google_sign_in, and sign_in_with_apple (spec 007 — the
/// plugins are implementation details of the provider; the consuming app has
/// zero direct imports of any of them).
///
/// The gateway never throws protocol failures — every plugin error is
/// normalized through [protocolCode] and returned as an error payload
/// (`{'error': {'code', 'message'}}`), which the [FirebaseAuthChannel]
/// surfaces typed. Requires `Firebase.initializeApp()` before first use.
class FirebasePluginsGateway implements FirebaseAuthGateway {
  final fb.FirebaseAuth auth;
  final GoogleSignIn google;

  FirebasePluginsGateway({fb.FirebaseAuth? auth, GoogleSignIn? googleSignIn})
    : auth = auth ?? fb.FirebaseAuth.instance,
      google = googleSignIn ?? GoogleSignIn.instance;

  /// The channel wiring this gateway's seams through the envelope and
  /// taxonomy — the recommended provider argument.
  FirebaseAuthChannel get channel => FirebaseAuthChannel(
    invoke: (method, args) async => (await call(method, args)).fold<Object?>(
      (payload) => payload,
      (failure) => <String, Object?>{
        'error': <String, Object?>{
          'code': failure.code ?? 'unknown',
          'message': failure.message,
        },
      },
    ),
    listen: events,
  );

  @override
  Future<Result<Map<String, Object?>?, AppFailure>> call(
    String method,
    Map<String, Object?> args,
  ) async {
    try {
      switch (method) {
        case 'signInAnonymously':
          return Ok(await _payloadFrom((await auth.signInAnonymously()).user));
        case 'signInWithGoogle':
          return Ok(await _payloadFrom(await _signInWithGoogle()));
        case 'signInWithApple':
          return Ok(await _payloadFrom(await _signInWithApple()));
        case 'refreshToken':
          return Ok(await _refreshToken(args));
        case 'signOut':
          await auth.signOut();
          return const Ok({'signedOut': true});
      }
      return Ok(_error('unknown_method', 'Unknown Firebase method: $method'));
    } on Object catch (e) {
      return Err(
        FirebaseAuthException(
          protocolCode(e),
          e.toString(),
        ).toFailure(provider: 'firebase'),
      );
    }
  }

  @override
  Stream<Object?> events(String method, Map<String, Object?> args) =>
      auth.idTokenChanges().asyncMap((fb.User? user) async {
        if (user == null) return null;
        try {
          return await _payloadFrom(user);
        } on Object catch (e) {
          return _error(protocolCode(e), e.toString());
        }
      });

  /// Normalizes a plugin error to the channel protocol's code: firebase's
  /// dashed network/rate-limit/cancellation codes map to the taxonomy, plugin
  /// cancellations collapse to `user_cancelled`, everything else is
  /// preserved verbatim.
  static String protocolCode(Object error) {
    if (error is fb.FirebaseAuthException) {
      return switch (error.code) {
        'network-request-failed' => 'network_request_failed',
        'too-many-requests' => 'too_many_requests',
        'user-cancelled' => 'user_cancelled',
        _ => error.code,
      };
    }
    if (error is SignInWithAppleAuthorizationException) {
      return switch (error.code) {
        AuthorizationErrorCode.canceled => 'user_cancelled',
        _ => error.code.name,
      };
    }
    if (error is GoogleSignInException) {
      return switch (error.code) {
        GoogleSignInExceptionCode.canceled => 'user_cancelled',
        _ => error.code.name,
      };
    }
    return 'provider_error';
  }

  // ── plugin flows ─────────────────────────────────────────────────────

  Future<fb.User?> _signInWithGoogle() async {
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('The Google sign-in returned no id token.');
    }
    return (await auth.signInWithCredential(
      fb.GoogleAuthProvider.credential(idToken: idToken),
    )).user;
  }

  Future<fb.User?> _signInWithApple() async {
    final rawNonce = _generateNonce();
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: const [
        AppleIDAuthorizationScopes.fullName,
        AppleIDAuthorizationScopes.email,
      ],
      nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
    );
    return (await auth.signInWithCredential(
      fb.OAuthProvider('apple.com').credential(
        idToken: apple.identityToken,
        accessToken: apple.authorizationCode,
        rawNonce: rawNonce,
      ),
    )).user;
  }

  Future<Map<String, Object?>?> _refreshToken(Map<String, Object?> args) async {
    final user = auth.currentUser;
    if (user == null) {
      return _error('no_credentials', 'No current Firebase user.');
    }
    return _payloadFrom(user, forceRefresh: true);
  }

  // ── payload helpers ──────────────────────────────────────────────────

  Future<Map<String, Object?>?> _payloadFrom(
    fb.User? user, {
    bool forceRefresh = false,
  }) async {
    if (user == null) return null;
    final result = await user.getIdTokenResult(forceRefresh);
    return {
      'uid': user.uid,
      'idToken': result.token,
      if (user.email != null) 'email': user.email,
      if (user.displayName != null) 'displayName': user.displayName,
      if (result.expirationTime != null)
        'expiresAt': result.expirationTime!.millisecondsSinceEpoch,
    };
  }

  Map<String, Object?> _error(String code, String message) => {
    'error': {'code': code, 'message': message},
  };

  String _generateNonce([int length = 32]) {
    const charset =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }
}
