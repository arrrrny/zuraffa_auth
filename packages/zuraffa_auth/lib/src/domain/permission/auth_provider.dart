import 'package:zuraffa_core/zuraffa_core.dart';

import '../entities/auth_token/auth_token.dart';
import '../entities/enums/auth_provider_kind.dart';

/// Credentials handed to a provider for sign-in.
class AuthCredentials {
  /// Provider-specific identifier (email, username, API key id…).
  final String identifier;

  /// Provider-specific secret (password, code, API key…).
  final String secret;

  /// Extra provider-specific parameters (scopes, codes…).
  final Map<String, String> extras;

  const AuthCredentials({
    required this.identifier,
    required this.secret,
    this.extras = const {},
  });
}

/// One provider adapter's result.
class AuthResult {
  /// The issued token bundle.
  final AuthToken token;

  /// The provider-assigned subject identifier.
  final String subject;

  /// Human display name when the provider reports one.
  final String? displayName;

  /// Email when the provider reports one.
  final String? email;

  const AuthResult({
    required this.token,
    required this.subject,
    this.displayName,
    this.email,
  });
}

/// A pluggable identity provider (the interface any auth backend
/// implements): password servers, OAuth IDPs, API-key gates, anonymous.
///
/// Every method is a capability-port call: it takes the trailing
/// [ZfaContext] and answers a typed [Result] — a raw exception never crosses
/// this boundary.
abstract class AuthProvider {
  /// The provider's unique id (e.g. 'kimi', 'github').
  String get id;

  /// What kind of provider this is.
  AuthProviderKind get kind;

  /// Authenticates with [credentials]; answers
  /// [AppFailure.unauthenticated] (code `invalid_credentials`) on rejection.
  Future<Result<AuthResult, AppFailure>> signIn(
    AuthCredentials credentials,
    ZfaContext context,
  );

  /// Refreshes [token] into a fresh bundle; answers
  /// [AppFailure.unauthenticated] (code `refresh_failed`) when the refresh
  /// token is rejected.
  Future<Result<AuthToken, AppFailure>> refresh(
    AuthToken token,
    ZfaContext context,
  );

  /// Revokes [token] best-effort; never answers an error for a transport
  /// failure.
  Future<Result<void, AppFailure>> signOut(AuthToken token, ZfaContext context);
}

/// A provider that can drive a long-lived token-exchange flow (spec 007,
/// zik_zak spec 1206 FR-7): a storefront backend consumes the provider's
/// short-lived identity token and exchanges it for its own session.
///
/// The stream emits [AuthResult] values (a `null` element is signed-out) and
/// surfaces every failure as an unwrapped [AppFailure] on `onError`.
abstract class CredentialStreamProvider {
  /// Broadcast stream of the provider's current credential.
  Stream<AuthResult?> get credentialStream;
}

/// The typed auth failure vocabulary shared by the service and the adapters.
abstract final class AuthFailures {
  /// The provider rejected the credentials.
  static AppFailure invalidCredentials(String provider) =>
      AppFailure.unauthenticated(
        message: '$provider rejected the credentials.',
        code: 'invalid_credentials',
        provider: provider,
      );

  /// The refresh token was rejected or expired.
  static AppFailure refreshFailed(String provider) =>
      AppFailure.unauthenticated(
        message: '$provider rejected the refresh token.',
        code: 'refresh_failed',
        provider: provider,
      );

  /// No provider registered under the requested id.
  static AppFailure unknownProvider(String provider) => AppFailure.notFound(
    message: 'No auth provider registered under "$provider".',
    code: 'unknown_provider',
  );

  /// No signed-in session exists.
  static AppFailure notSignedIn() => AppFailure.unauthenticated(
    message: 'No active auth session.',
    code: 'not_signed_in',
  );
}
