import 'package:zuraffa_core/zuraffa_core.dart';

import '../domain/entities/auth_token/auth_token.dart';
import '../domain/entities/enums/auth_provider_kind.dart';
import '../domain/permission/auth_provider.dart';
import 'firebase_auth_exception.dart';
import 'firebase_auth_gateway.dart';

export 'firebase_auth_exception.dart';
export 'firebase_auth_gateway.dart';

/// The Firebase adapter on the [AuthProvider] port (spec 007): anonymous,
/// Google, and Apple sign-in dispatched over the injected
/// [FirebaseAuthGateway], plus the [CredentialStreamProvider] capability the
/// vendure-style token exchange consumes.
///
/// Every port answer is a typed [Result]: a gateway failure is normalized to
/// an [AppFailure] at this boundary, never thrown.
class FirebaseAuthProvider implements AuthProvider, CredentialStreamProvider {
  /// The gateway every gateway method dispatches through.
  final FirebaseAuthGateway gateway;

  /// Which of the three sign-in methods this instance performs.
  final FirebaseSignInMethod method;

  @override
  final String id;

  /// [FirebaseSignInMethod.anonymous] by default; the default id is
  /// `firebase-<method>` so the three method instances can coexist in one
  /// [AuthService] — pass [id] to override.
  FirebaseAuthProvider({
    required this.gateway,
    this.method = FirebaseSignInMethod.anonymous,
    String? id,
  }) : id = id ?? 'firebase-${method.name}';

  @override
  AuthProviderKind get kind => switch (method) {
    FirebaseSignInMethod.anonymous => AuthProviderKind.anonymous,
    FirebaseSignInMethod.google ||
    FirebaseSignInMethod.apple => AuthProviderKind.oauth,
  };

  static const Map<FirebaseSignInMethod, String> _signInMethods = {
    FirebaseSignInMethod.anonymous: 'signInAnonymously',
    FirebaseSignInMethod.google: 'signInWithGoogle',
    FirebaseSignInMethod.apple: 'signInWithApple',
  };

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  ) async {
    try {
      // The sign-in identity is chosen by the plugin flow (the Google/Apple
      // account picker, anonymous server-side) — only the provider-specific
      // extras (nonces, scopes) travel through.
      final payload = await _invoke(_signInMethods[method]!, {
        ...credentials.extras,
      });
      final subject = _string(payload, 'uid');
      final identityToken = _string(payload, 'idToken');
      return Ok(
        AuthResult(
          token: AuthToken.fromTrusted(
            accessToken: identityToken,
            tokenType: (payload['tokenType'] as String?) ?? 'Bearer',
            expiresAt: payload['expiresAt'] as int?,
            scope: payload['scope'] as String?,
          ),
          subject: subject,
          displayName: payload['displayName'] as String?,
          email: payload['email'] as String?,
        ),
      );
    } on Object catch (e) {
      return Err(_failure(e));
    }
  }

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  ) async {
    try {
      final payload = await _invoke('refreshToken', {
        'accessToken': token.accessToken,
        'refreshToken': token.refreshToken,
        'tokenType': token.tokenType,
        'expiresAt': token.expiresAt,
        'scope': token.scope,
        'forceRefresh': true,
      });
      return Ok(
        AuthToken.fromTrusted(
          accessToken: _string(payload, 'idToken'),
          refreshToken: payload['refreshToken'] as String?,
          tokenType: (payload['tokenType'] as String?) ?? 'Bearer',
          expiresAt: payload['expiresAt'] as int?,
          scope: payload['scope'] as String?,
        ),
      );
    } on Object catch (e) {
      return Err(_failure(e));
    }
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext context,
  ) async {
    // Best-effort revocation: every failure (typed or transport) is
    // swallowed — sign-out must never surface an error.
    try {
      await gateway.call('signOut', {'accessToken': token.accessToken});
    } on Object {
      // Deliberately ignored (see above): sign-out never surfaces an error.
    }
    return const Ok<void, AppFailure>(null);
  }

  @override
  Stream<AuthResult?> get credentialStream => Stream.multi((controller) {
    // No manual replay on top of the gateway protocol: `events` delivers
    // the current credential as its first emission (the plugins gateway
    // wraps firebase_auth's idTokenChanges, which fires the current user on
    // listen), so a re-subscribing consumer receives the current credential
    // exactly once.
    final sub = gateway.events('credentialChanges', const {}).listen((event) {
      // A throw from a data handler would escape as an unhandled zone error
      // (and stop the stream) instead of reaching the consumer's onError, so
      // surface it typed on the stream.
      final AuthResult? snapshot;
      try {
        snapshot = _snapshotFrom(event);
      } on Object catch (e) {
        controller.addError(_failure(e));
        return;
      }
      controller.add(snapshot);
    }, onError: (Object e) => controller.addError(_failure(e)));
    controller.onCancel = () => sub.cancel();
  });

  // ── internals ───────────────────────────────────────────────────────

  Future<Map<String, Object?>> _invoke(
    String method,
    Map<String, Object?> args,
  ) async {
    final result = await gateway.call(method, args);
    if (result.isErr) throw result.errorOrNull!;
    final payload = result.valueOrNull;
    if (payload == null) {
      throw FirebaseAuthException(
        'empty_response',
        'The Firebase call "$method" returned no payload.',
      );
    }
    return payload;
  }

  AuthResult? _snapshotFrom(Object? event) {
    if (event == null) return null;
    if (event is! Map) {
      throw FirebaseAuthException(
        'malformed_response',
        'The credential stream carried a non-map event: $event',
      );
    }
    final uid = event['uid'];
    final idToken = event['idToken'];
    if (uid is! String || idToken is! String) {
      // The consumer's contract: a credential with no uid or no identity
      // token is signed-out.
      return null;
    }
    return AuthResult(
      token: AuthToken.fromTrusted(
        accessToken: idToken,
        tokenType: (event['tokenType'] as String?) ?? 'Bearer',
        expiresAt: event['expiresAt'] as int?,
      ),
      subject: uid,
      displayName: event['displayName'] as String?,
      email: event['email'] as String?,
    );
  }

  String _string(Map<String, Object?> payload, String key) {
    final value = payload[key];
    if (value is! String || value.isEmpty) {
      throw FirebaseAuthException(
        'malformed_response',
        'The Firebase payload carries no $key.',
      );
    }
    return value;
  }

  /// Normalizes a gateway failure to the typed [AppFailure] vocabulary.
  AppFailure _failure(Object error) {
    if (error is AppFailure) return error;
    if (error is FirebaseAuthException) return error.toFailure(provider: id);
    return AppFailure.unexpected(
      message: error.toString(),
      code: 'channel_error',
    );
  }
}
