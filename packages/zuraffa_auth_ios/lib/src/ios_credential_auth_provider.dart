import 'package:zuraffa_auth/zuraffa_auth.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'ios_auth_channel.dart';
import 'ios_auth_context.dart';
import 'ios_auth_exception.dart';

/// The iOS authorization provider: platform-authorization sign-in (Sign in
/// with Apple-shaped) speaking the zuraffa_auth [AuthProvider] contract over
/// the injected [IosAuthChannel].
class IosCredentialAuthProvider implements AuthProvider {
  static const String defaultId = 'ios-authorization';

  final IosAuthChannel channel;
  final IosAuthContext context;
  @override
  final String id;

  const IosCredentialAuthProvider({
    required this.channel,
    this.context = const IosAuthContext(bundleId: 'unknown', teamId: 'unknown'),
    this.id = defaultId,
  });

  @override
  AuthProviderKind get kind => AuthProviderKind.biometric;

  @override
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext zfaContext,
  ) async {
    final invoked = await _invoke('authorize', {
      'identifier': credentials.identifier,
      'secret': credentials.secret,
      ...credentials.extras,
    });
    if (invoked.isErr) return Err(invoked.errorOrNull!);
    final payload = invoked.valueOrNull!;
    final token = _tokenFrom(payload);
    if (token.isErr) return Err(token.errorOrNull!);
    final subject = payload['subject'];
    if (subject is! String) {
      return Err(
        const IosAuthException(
          'malformed_response',
          'The authorization payload carries no subject.',
          recoverable: false,
        ).toFailure(),
      );
    }
    return Ok(
      AuthResult(
        token: token.valueOrNull!,
        subject: subject,
        displayName: payload['displayName'] as String?,
        email: payload['email'] as String?,
      ),
    );
  }

  @override
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext zfaContext,
  ) async {
    final invoked = await _invoke('refreshCredential', {
      'accessToken': token.accessToken,
      'refreshToken': token.refreshToken,
      'tokenType': token.tokenType,
      'expiresAt': token.expiresAt,
      'scope': token.scope,
    });
    if (invoked.isErr) return Err(invoked.errorOrNull!);
    return _tokenFrom(invoked.valueOrNull!);
  }

  @override
  Future<Result<void, AppFailure>> signOut(
    AuthToken token,
    ZfaContext zfaContext,
  ) async {
    // Best-effort revocation: every failure (typed or transport) is
    // swallowed — sign-out must never surface an error.
    await channel.call('revokeCredential', {
      'accessToken': token.accessToken,
      ..._contextArgs,
    });
    return const Ok<void, AppFailure>(null);
  }

  Future<Result<Map<String, Object?>, AppFailure>> _invoke(
    String method,
    Map<String, Object?> args,
  ) async {
    final result = await channel.call(method, {...args, ..._contextArgs});
    if (result.isErr) return Err(result.errorOrNull!);
    final payload = result.valueOrNull;
    if (payload == null) {
      return Err(
        IosAuthException(
          'empty_response',
          'The platform call "$method" returned no payload.',
          recoverable: false,
        ).toFailure(),
      );
    }
    return Ok(payload);
  }

  Map<String, Object?> get _contextArgs => {
    'bundleId': context.bundleId,
    'teamId': context.teamId,
  };

  Result<AuthToken, AppFailure> _tokenFrom(Map<String, Object?> payload) {
    final accessToken = payload['accessToken'];
    if (accessToken is! String) {
      return Err(
        const IosAuthException(
          'malformed_response',
          'The authorization payload carries no accessToken.',
          recoverable: false,
        ).toFailure(),
      );
    }
    return Ok(
      AuthToken.fromTrusted(
        accessToken: accessToken,
        refreshToken: payload['refreshToken'] as String?,
        tokenType: (payload['tokenType'] as String?) ?? 'Bearer',
        expiresAt: payload['expiresAt'] as int?,
        scope: payload['scope'] as String?,
      ),
    );
  }
}
