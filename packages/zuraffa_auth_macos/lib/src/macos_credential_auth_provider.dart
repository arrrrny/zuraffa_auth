import 'package:zuraffa_auth/zuraffa_auth.dart';

import 'macos_auth_channel.dart';
import 'macos_auth_context.dart';
import 'macos_auth_exception.dart';

/// The macOS authorization provider: local-authorization sign-in
/// (LocalAuthentication-shaped) speaking the zuraffa_auth [AuthProvider]
/// contract over the injected [MacosAuthChannel].
class MacosCredentialAuthProvider implements AuthProvider {
  static const String defaultId = 'macos-authorization';

  final MacosAuthChannel channel;
  final MacosAuthContext context;
  final bool dataProtection;
  @override
  final String id;

  const MacosCredentialAuthProvider({
    required this.channel,
    this.context = const MacosAuthContext(bundleId: 'unknown', teamId: 'unknown'),
    this.dataProtection = true,
    this.id = defaultId,
  });

  @override
  AuthProviderKind get kind => AuthProviderKind.biometric;

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async {
    final payload = await _invoke('authorize', {
      'identifier': credentials.identifier,
      'secret': credentials.secret,
      ...credentials.extras,
    });
    final token = _tokenFrom(payload);
    final subject = payload['subject'];
    if (subject is! String) {
      throw const MacosAuthException(
        'malformed_response',
        'The authorization payload carries no subject.',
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
      throw MacosAuthException(
        'empty_response',
        'The platform call "$method" returned no payload.',
        recoverable: false,
      );
    }
    return payload;
  }

  Map<String, Object?> get _contextArgs => {
        'bundleId': context.bundleId,
        'teamId': context.teamId,
        'dataProtection': dataProtection,
      };

  AuthToken _tokenFrom(Map<String, Object?> payload) {
    final accessToken = payload['accessToken'];
    if (accessToken is! String) {
      throw const MacosAuthException(
        'malformed_response',
        'The authorization payload carries no accessToken.',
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
