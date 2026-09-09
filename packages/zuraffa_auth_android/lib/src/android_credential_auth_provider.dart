import 'package:zuraffa_auth/zuraffa_auth.dart';

import 'android_auth_channel.dart';
import 'android_auth_context.dart';
import 'android_auth_exception.dart';

/// The Android credential provider: platform credential sign-in
/// (Credential-Manager-shaped) speaking the zuraffa_auth [AuthProvider]
/// contract over the injected [AndroidAuthChannel].
class AndroidCredentialAuthProvider implements AuthProvider {
  static const String defaultId = 'android-credential';

  final AndroidAuthChannel channel;
  final AndroidAuthContext context;
  @override
  final String id;

  const AndroidCredentialAuthProvider({
    required this.channel,
    this.context = const AndroidAuthContext(
      packageName: 'unknown',
      signatureHash: 'unknown',
    ),
    this.id = defaultId,
  });

  @override
  AuthProviderKind get kind => AuthProviderKind.biometric;

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async {
    final payload = await _invoke('getCredential', {
      'identifier': credentials.identifier,
      'secret': credentials.secret,
      ...credentials.extras,
    });
    final token = _tokenFrom(payload);
    final subject = payload['subject'];
    if (subject is! String) {
      throw const AndroidAuthException(
        'malformed_response',
        'The credential payload carries no subject.',
        recoverable: false,
      );
    }
    return AuthResult(
      token: token,
      subject: subject,
      displayName: payload['displayName'] as String?,
      email: payload['email'] as String?,
    );
  }

  @override
  Future<AuthToken> refresh(AuthToken token) async =>
      _tokenFrom(await _invoke('refreshCredential', {
        'accessToken': token.accessToken,
        'refreshToken': token.refreshToken,
        'tokenType': token.tokenType,
        'expiresAt': token.expiresAt,
        'scope': token.scope,
      }));

  @override
  Future<void> signOut(AuthToken token) async {
    // Best-effort revocation: every failure (typed or transport) is
    // swallowed — sign-out must never throw.
    try {
      await channel.call('revokeCredential', {
        'accessToken': token.accessToken,
        ..._contextArgs,
      });
    } catch (_) {}
  }

  Future<Map<String, Object?>> _invoke(
    String method,
    Map<String, Object?> args,
  ) async {
    final payload = await channel.call(method, {...args, ..._contextArgs});
    if (payload == null) {
      throw AndroidAuthException(
        'empty_response',
        'The platform call "$method" returned no payload.',
        recoverable: false,
      );
    }
    return payload;
  }

  Map<String, Object?> get _contextArgs => {
        'packageName': context.packageName,
        'signatureHash': context.signatureHash,
      };

  AuthToken _tokenFrom(Map<String, Object?> payload) {
    final accessToken = payload['accessToken'];
    if (accessToken is! String) {
      throw const AndroidAuthException(
        'malformed_response',
        'The credential payload carries no accessToken.',
        recoverable: false,
      );
    }
    return AuthToken(
      accessToken: accessToken,
      refreshToken: payload['refreshToken'] as String?,
      tokenType: (payload['tokenType'] as String?) ?? 'Bearer',
      expiresAt: payload['expiresAt'] as int?,
      scope: payload['scope'] as String?,
    );
  }
}
