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
abstract class AuthProvider {
  /// The provider's unique id (e.g. 'kimi', 'github').
  String get id;

  /// What kind of provider this is.
  AuthProviderKind get kind;

  /// Authenticates with [credentials]; throws
  /// [AuthException.invalidCredentials] on rejection.
  Future<AuthResult> signIn(AuthCredentials credentials);

  /// Refreshes [token] into a fresh bundle; throws
  /// [AuthException.refreshFailed] when the refresh token is rejected.
  Future<AuthToken> refresh(AuthToken token);

  /// Revokes [token] best-effort; never throws.
  Future<void> signOut(AuthToken token);
}

/// A provider that can drive a long-lived token-exchange flow (spec 007,
/// zik_zak spec 1206 FR-7): a storefront backend consumes the provider's
/// short-lived identity token and exchanges it for its own session.
///
/// The capability is deliberately separate from [AuthProvider] — providers
/// without an exchange flow (password servers, local authorization) don't
/// carry it — and consumers probe for it:
///
/// ```dart
/// if (provider is CredentialStreamProvider) {
///   provider.credentialStream.listen(exchange);
/// }
/// ```
abstract class CredentialStreamProvider {
  /// Broadcast stream of the provider's current credential: the current
  /// [AuthResult] arrives on subscription, every subsequent change arrives
  /// as it happens, and a `null` element is signed-out. For exchange flows
  /// the identity token is the result token's [AuthToken.accessToken]
  /// (short-lived JWT the backend verifies) and [AuthResult.subject] is the
  /// provider-assigned user id.
  Stream<AuthResult?> get credentialStream;
}

/// Recoverable, typed auth error.
class AuthException implements Exception {
  /// Machine-readable reason, stable across releases.
  final String code;

  /// Human-readable description.
  final String message;

  const AuthException(this.code, this.message);

  /// The provider rejected the credentials.
  factory AuthException.invalidCredentials(String provider) => AuthException(
    'invalid_credentials',
    '$provider rejected the credentials.',
  );

  /// The refresh token was rejected or expired.
  factory AuthException.refreshFailed(String provider) =>
      AuthException('refresh_failed', '$provider rejected the refresh token.');

  /// No provider registered under the requested id.
  factory AuthException.unknownProvider(String provider) => AuthException(
    'unknown_provider',
    'No auth provider registered under "$provider".',
  );

  /// No signed-in session exists.
  factory AuthException.notSignedIn() =>
      const AuthException('not_signed_in', 'No active auth session.');

  @override
  String toString() => 'AuthException($code): $message';
}
