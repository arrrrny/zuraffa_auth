The **AuthProvider** port is the foundational contract that decouples authentication backends from application logic. Every authentication method—password servers, OAuth providers, platform biometrics, Firebase—implements this single interface, translating provider-specific protocols into a uniform request/response shape with typed, recoverable failures. This architectural pattern enables applications to swap authentication providers without touching business logic while maintaining type safety across the authentication boundary.

## The Port Contract: Three Methods, One Interface

The AuthProvider abstraction defines four essential operations that every authentication backend must support. The interface is deliberately minimal—sign in, refresh, sign out—with each method accepting or returning domain entities rather than provider-specific payloads. This creates a clean separation where the **AuthService** orchestrates authentication flows while providers handle protocol translation.

The sign-in method accepts **AuthCredentials** (identifier, secret, and provider-specific extras) and returns an **AuthResult** containing the issued token bundle, subject identifier, and optional profile fields. The refresh method takes an existing **AuthToken** and returns a fresh one, while sign-out performs best-effort token revocation that must never throw. Each provider declares its unique identifier and kind (password, oauth, apiKey, anonymous, biometric), enabling the service to route requests and apps to reason about provider capabilities.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63)

## Credentials and Results: The Data Envelope

**AuthCredentials** encapsulates everything needed to authenticate: a provider-specific identifier (email, username, API key ID), a secret (password, code, key), and an extras map for additional parameters like OAuth scopes or nonce values. The extras map is the extension point—Firebase passes nonces through it, platform adapters forward context metadata, and custom providers can define their own conventions without breaking the port contract.

**AuthResult** is the success envelope: it carries the authenticated subject (the provider-assigned user ID), the issued **AuthToken** (access token, optional refresh token, expiry, scope), and optional profile data (displayName, email). The AuthService transforms this result into an **AuthSession** by combining it with provider metadata and timestamps. This separation keeps the port focused on authentication while the service owns session lifecycle.

```mermaid
graph LR
    A[AuthCredentials] --> B[Provider.signIn]
    B --> C[AuthResult]
    C --> D[AuthToken]
    C --> E[subject: String]
    C --> F[displayName?]
    C --> G[email?]
    D --> H[AuthSession]
    E --> H
    F --> H
    G --> H
```

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L4-L42), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L114-L133)

## Typed Failures: AuthException as the Recovery Contract

Every authentication failure surfaces as an **AuthException** with a machine-readable code and human-readable message. The code is the stable contract—applications switch on it to drive UI flows, and it remains consistent across releases. Four factory constructors cover the canonical failure modes: `invalidCredentials` when the provider rejects the input, `refreshFailed` when a refresh token is rejected, `unknownProvider` when no provider matches the requested ID, and `notSignedIn` when operations require an active session.

The typed failure approach eliminates stringly-typed error handling and ensures that recoverability is explicit. A failed sign-in with `invalid_credentials` prompts the UI to show an error and retry; an `unknown_provider` signals a configuration bug; a `refresh_failed` might trigger re-authentication. Because AuthException implements Exception and carries structured data, callers can pattern-match on the code without parsing messages.

| Code | Factory | When Raised | Typical Recovery |
|------|---------|-------------|------------------|
| `invalid_credentials` | `AuthException.invalidCredentials(provider)` | Provider rejects sign-in attempt | Show error, allow retry |
| `refresh_failed` | `AuthException.refreshFailed(provider)` | Refresh token rejected or expired | Re-authenticate user |
| `unknown_provider` | `AuthException.unknownProvider(id)` | No provider registered under ID | Configuration error, fix registration |
| `not_signed_in` | `AuthException.notSignedIn()` | Operation requires active session | Prompt sign-in |

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L44-L73)

## The Provider ID and Kind: Routing and Capability Declaration

Each provider declares a unique string **id** (like `'kimi'`, `'github'`, `'firebase-google'`) that the AuthService uses as a routing key. The id is how apps select which provider to invoke—`auth.signIn('github', credentials)` routes to the GitHub provider. Providers can share a backend (three FirebaseAuthProvider instances with different methods) as long as their ids differ, enabling multiple authentication options in one service.

The **AuthProviderKind** enum categorizes the provider's authentication style: `password` for credential-based, `oauth` for delegated authorization, `apiKey` for key-based, `anonymous` for no-user flows, and `biometric` for platform authentication. This kind flows into the **AuthIdentity** entity, letting apps reason about the authentication method after the fact. The enum is generated by Zorphy and lives in the entities layer, shared across all providers.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L46-L52), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L1-L5), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L38-L55)

## Provider Implementations: Translating Protocols to the Port

Every adapter follows the same pattern: accept AuthCredentials, invoke a backend (platform channel, Firebase gateway, HTTP API), decode the response into AuthResult, and map failures to AuthException. The **FirebaseAuthProvider** dispatches to anonymous, Google, or Apple flows via an injected gateway, translating the gateway's map payloads into typed results. The **AndroidCredentialAuthProvider** and **IosCredentialAuthProvider** invoke platform channels, mapping native credential payloads and surfacing platform errors as typed exceptions.

The key invariant: providers never leak transport or protocol exceptions. A Firebase plugin error becomes FirebaseAuthException (which extends the error taxonomy), a platform channel failure becomes AndroidAuthException or IosAuthException, and credential rejection becomes AuthException.invalidCredentials. This ensures the AuthService and calling code handle only typed, documented failures—never raw platform exceptions that vary across environments.

| Provider | Backend | Sign-In Method | Refresh Method | Sign-Out Method |
|----------|---------|----------------|----------------|-----------------|
| FirebaseAuthProvider | FirebaseAuthGateway | `signInAnonymously`, `signInWithGoogle`, `signInWithApple` | `refreshToken` | `signOut` |
| AndroidCredentialAuthProvider | AndroidAuthChannel | `getCredential` | `refreshCredential` | `revokeCredential` |
| IosCredentialAuthProvider | IosAuthChannel | `authorize` | `refreshCredential` | `revokeCredential` |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L112), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L30-L74), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L27-L71)

## The CredentialStreamProvider Extension: Event-Driven Identity

Some providers support a **CredentialStreamProvider** capability beyond the base port: a broadcast stream that emits the current credential on subscription and every subsequent change as it happens. A `null` emission signals signed-out state. This capability serves token-exchange flows where a storefront backend consumes short-lived identity tokens—the Firebase provider exposes its credential stream, and the exchange consumer listens for credential changes to trigger backend synchronization.

The capability is deliberately separate from AuthProvider because not all providers have an event model. Password servers and local authorization are request/response only. Consumers probe for the capability with `if (provider is CredentialStreamProvider)` and subscribe when present. This keeps the base port minimal while supporting advanced flows without forcing all providers to implement streams they don't need.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136)

## AuthToken: The Portable Credential Bundle

**AuthToken** is the wire format for credentials—a Zorphy-generated entity with accessToken (required), refreshToken (optional), tokenType (defaults to "Bearer"), expiresAt (epoch milliseconds, nullable for non-expiring tokens), and scope (optional). This structure is provider-agnostic: OAuth providers populate all fields, platform adapters map their native token formats, and Firebase includes the identity token as accessToken.

The token flows through the entire lifecycle: providers issue it in AuthResult, the AuthService persists it in AuthSession, and refresh operations take and return it. The expiresAt field drives the refresh window logic—when `now + refreshWindowMs >= expiresAt`, the service auto-refreshes. A null expiresAt means the token never expires and is never refreshed, supporting API-key scenarios where the key is long-lived.

Sources: [auth_token.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.dart#L1-L18), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L135-L139)

## Provider Registration and the AuthService

The AuthService constructor accepts an iterable of providers and builds an internal map keyed by provider.id. This registration-time routing means sign-in calls are O(1) lookups—`auth.signIn('github', creds)` retrieves the provider with id `'github'` and invokes its signIn method. If the id doesn't exist, the service throws AuthException.unknownProvider before any authentication attempt.

The service also handles the case where a persisted session references a provider that's no longer registered (perhaps removed in a code update). When refresh or sign-out encounters an unknown provider ID from the stored session, it raises AuthException.unknownProvider rather than silently succeeding. This surfaces configuration errors immediately instead of leaving the app in an inconsistent state.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L51), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L60-L63), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L141-L149)

## Testing the Port: Scripted Providers and Typed Assertions

The test suite demonstrates the port's testability: a **FakePasswordProvider** implements AuthProvider with scripted responses (valid credentials return a token, invalid credentials throw AuthException.invalidCredentials). Tests verify that the AuthService correctly routes to the provider, handles typed failures, and persists only successful sessions. The fake provider tracks call counts (refreshCalls, revokeCalls) to verify the service invokes the right methods.

Typed failure assertions use `throwsA(isA<AuthException>().having((e) => e.code, 'code', 'invalid_credentials'))` to verify both the exception type and the stable code. This pattern ensures that failures remain recoverable and machine-readable across refactors. The test suite covers the full lifecycle: sign-in success and failure, unknown provider, token refresh with expiry logic, best-effort sign-out, and session restoration across service instances.

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L1-L195)

## Integration with Platform Adapters

Platform adapters (Android, iOS, macOS) implement AuthProvider by wrapping platform-specific authentication APIs behind a channel abstraction. The **AndroidCredentialAuthProvider** maps Credential Manager flows, the **IosCredentialAuthProvider** wraps Sign in with Apple, and each declares `AuthProviderKind.biometric`. They follow the same contract: decode platform payloads into AuthResult, map platform errors to typed exceptions (AndroidAuthException, IosAuthException), and swallow sign-out failures.

The platform package layer (zuraffa_auth_platform) provides shared error taxonomy and envelope decoding, ensuring that platform-specific exceptions carry consistent codes and recoverability flags. This allows apps to handle failures uniformly whether they come from Firebase, a platform adapter, or a custom HTTP provider—the AuthException contract is the universal failure interface.

Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L1-L113), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L1-L110)

## The Port in the Architecture

The AuthProvider port sits at the hexagonal architecture's application boundary—it's the interface that domain logic (AuthService) uses to interact with external authentication systems (providers). The dependency direction is pure: the core package defines the port, and adapters (Firebase, platform packages) depend on the core to implement it. This inversion means the core has zero knowledge of specific providers; it only knows the contract.

The port's stability is enforced by the spec conformance suite, which verifies that the interface shape (method signatures, exception codes, entity fields) matches the specification. Any change to the port requires a spec update and conformance test adjustment, preventing accidental breaking changes. This discipline ensures that the dozens of providers across the ecosystem remain compatible with the core service.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L1-L121), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L25), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L1-L28)

## Next Steps

Now that you understand the AuthProvider port contract, continue with:

- **[AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out)** — See how the service orchestrates providers, manages the refresh window, and persists sessions
- **[FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch)** — Deep dive into the Firebase adapter's three-method dispatch pattern
- **[Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store)** — Explore platform credential integration and encrypted persistence
- **[Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables)** — Understand how platform adapters map native errors to typed, recoverable failures