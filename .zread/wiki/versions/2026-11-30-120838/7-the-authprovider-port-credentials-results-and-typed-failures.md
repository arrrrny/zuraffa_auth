Every authentication library eventually forces a decision: how does app code talk to an identity backend without knowing anything about that backend? In `zuraffa_auth` the answer is a single small Dart interface called the **AuthProvider port**. It is the plug-in seam of the whole system — password servers, OAuth identity providers, API-key gates, anonymous flows, and Firebase all become interchangeable behind it. This page dissects that port piece by piece: the credentials you hand in, the result you get back, the four-method contract every backend implements, and the typed, machine-readable failures that make authentication recoverable instead of mysterious. By the end you will be able to read any adapter in the family and recognize the same contract, and you will know exactly what it takes to write your own provider.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L16)

## The Port in One Picture

Before diving into individual types, it helps to see how the pieces relate. The diagram below is a **class diagram**: boxes are types, arrows labeled `implements` point from a concrete backend up to the abstract port it fulfills, and arrows labeled `uses` show which data types flow through the contract. Read it top-to-bottom — the abstract `AuthProvider` sits at the top as the contract, the concrete providers hang beneath it, and the data types (`AuthCredentials`, `AuthResult`, `AuthToken`) are the vocabulary that travels across the contract.

```mermaid
classDiagram
    class AuthProvider {
        <<abstract>>
        +String id
        +AuthProviderKind kind
        +signIn(AuthCredentials) Future~AuthResult~
        +refresh(AuthToken) Future~AuthToken~
        +signOut(AuthToken) Future~void~
    }
    class CredentialStreamProvider {
        <<abstract>>
        +Stream~AuthResult?~ credentialStream
    }
    class AuthCredentials {
        +String identifier
        +String secret
        +Map~String,String~ extras
    }
    class AuthResult {
        +AuthToken token
        +String subject
        +String? displayName
        +String? email
    }
    class AuthToken {
        +String accessToken
        +String? refreshToken
        +String tokenType
        +int? expiresAt
        +String? scope
    }
    class AuthException {
        +String code
        +String message
    }
    class FirebaseAuthProvider
    class AndroidCredentialAuthProvider
    class FakePasswordProvider

    AuthProvider <|.. FirebaseAuthProvider
    AuthProvider <|.. AndroidCredentialAuthProvider
    AuthProvider <|.. FakePasswordProvider
    CredentialStreamProvider <|.. FirebaseAuthProvider
    AuthProvider ..> AuthCredentials : uses
    AuthProvider ..> AuthResult : returns
    AuthProvider ..> AuthToken : refreshes
    AuthResult *-- AuthToken
    AuthProvider ..> AuthException : throws
```

The single most important takeaway from this picture: **`AuthProvider` is an abstract class, not a base class you inherit behavior from.** It carries no implementation at all — it is a pure contract. Everything a backend actually does (talk to a channel, call an HTTP API, show an account picker) lives in the concrete class that `implements` it. That is what makes the seam swappable.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L86), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L48), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L28)

## AuthCredentials: What You Hand In

`AuthCredentials` is the input envelope for sign-in. It is a tiny immutable value object with three fields, and its whole design philosophy is *provider-agnostic core plus an escape hatch*. The `identifier` and `secret` cover the common shape (an email and a password, a username and a code), while `extras` is an open `Map<String, String>` for anything provider-specific — OAuth scopes, a one-time code, a nonce — so the port never needs to change when a new backend needs a new parameter.

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `identifier` | `String` | yes | Provider-specific identifier (email, username, API-key id…) |
| `secret` | `String` | yes | Provider-specific secret (password, code, API key…) |
| `extras` | `Map<String, String>` | no (defaults to `const {}`) | Extra provider-specific parameters (scopes, codes, nonces…) |

The class is `const`-constructible and every field is `final`, so a credentials object is a frozen snapshot — safe to pass across async boundaries and impossible to mutate mid-flight. Notice that the Firebase adapter treats `identifier` and `secret` as largely irrelevant (the account is chosen by a plugin flow) and instead reads what it needs from `extras`, which is exactly the flexibility the escape hatch was designed for.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L4-L20), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L70)

## AuthResult: What You Get Back

When a provider accepts credentials, it returns an `AuthResult` — the output envelope. It bundles the freshly issued `AuthToken` together with the provider's view of *who* just signed in: a required `subject` (the provider-assigned user id) and two optional human-facing fields, `displayName` and `email`, that a provider reports only when it has them.

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `token` | `AuthToken` | yes | The issued token bundle |
| `subject` | `String` | yes | The provider-assigned subject identifier |
| `displayName` | `String?` | no | Human display name when the provider reports one |
| `email` | `String?` | no | Email when the provider reports one |

The split between required and optional is deliberate. `token` and `subject` are the non-negotiable minimum for a usable session, while `displayName` and `email` are conveniences. This is why the service layer can safely fall back to the subject when a provider omits a display name — the port guarantees a subject always exists, but never promises a pretty name.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L22-L42), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L114-L133)

## The Contract: Four Members, Zero Surprises

The `AuthProvider` abstract class is the heart of the port. It declares exactly two identity getters and three operations. That minimalism is the point — a backend only has to answer five questions to be a first-class citizen of the auth system.

| Member | Kind | Returns | Contract |
| --- | --- | --- | --- |
| `id` | getter | `String` | The provider's unique id (e.g. `'kimi'`, `'github'`) |
| `kind` | getter | `AuthProviderKind` | What flavor of provider this is |
| `signIn(credentials)` | method | `Future<AuthResult>` | Authenticates; throws `AuthException.invalidCredentials` on rejection |
| `refresh(token)` | method | `Future<AuthToken>` | Exchanges a token for a fresh bundle; throws `AuthException.refreshFailed` when rejected |
| `signOut(token)` | method | `Future<void>` | Revokes the token best-effort; **never throws** |

Two of these members carry strong, non-obvious promises that are worth internalizing early. First, `signIn` and `refresh` are *typed-failure* methods: the doc comments name the exact exception factory each must throw on rejection, so callers can branch on a stable `code` rather than parsing messages. Second, `signOut` is explicitly documented as **never throwing** — revocation is a courtesy, and every real implementation honors this by wrapping its transport call in a `try/catch` that swallows everything. If you write a provider and let `signOut` throw, you have broken the contract even if your happy path works.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L105-L112)

## AuthProviderKind: The Flavor Tag

`kind` returns an `AuthProviderKind`, a small auto-generated enum that labels the *category* of the backend. It is not a behavior switch — nothing dispatches on it — it is descriptive metadata that travels into the persisted identity so a restored session remembers what kind of provider produced it.

| Value | Typical backend |
| --- | --- |
| `password` | Email/password servers |
| `oauth` | Google, Apple, GitHub-style IDPs |
| `apiKey` | API-key gates |
| `anonymous` | Device-scoped anonymous sessions |
| `biometric` | Platform credential / biometric flows |

Because the enum is generated by the Zorphy workflow (the same generator that produces the entities), adding a new flavor is a schema change rather than a hand-edited switch — a detail covered fully in [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow).

Sources: [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L1-L5), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L50-L55)

## AuthToken: The Bundle That Flows Through

`AuthToken` is the currency of the port. It is the token bundle a provider hands out from `signIn`, the input and output of `refresh`, and the thing `signOut` revokes. The port itself only ever moves `AuthToken` values around — it never inspects them — which is why the same contract works for a short-lived JWT and a long-lived opaque token alike.

| Field | Type | Meaning |
| --- | --- | --- |
| `accessToken` | `String` | The credential actually presented to APIs |
| `refreshToken` | `String?` | Optional token used to obtain a fresh access token |
| `tokenType` | `String` | The scheme (typically `'Bearer'`) |
| `expiresAt` | `int?` | Expiry as epoch milliseconds; `null` means “never expires” |
| `scope` | `String?` | Optional granted scope |

The single most consequential field for behavior is `expiresAt`: a `null` expiry is the port's way of saying “this token never needs refreshing,” and the service layer honors that by never attempting a refresh on it. The full field-by-field treatment of this generated entity lives in [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow); here it matters only as the payload that the four contract methods pass back and forth.

Sources: [auth_token.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.dart#L9-L17), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L1-L2)

## Typed Failures: AuthException and Its Stable Codes

The port's most underrated feature is that failure is *data*, not an accident. `AuthException` is a small `implements Exception` class with two fields — a machine-readable `code` that is stable across releases, and a human-readable `message`. Rather than throwing bare exceptions with ad-hoc strings, the port ships four named factory constructors, each pinning a specific code. Callers branch on `code`, never on message text, so a UI can reliably distinguish “wrong password” from “session expired” from “that provider doesn't exist.”

| Factory | `code` | When it fires |
| --- | --- | --- |
| `AuthException.invalidCredentials(provider)` | `invalid_credentials` | The provider rejected the credentials |
| `AuthException.refreshFailed(provider)` | `refresh_failed` | The refresh token was rejected or expired |
| `AuthException.unknownProvider(provider)` | `unknown_provider` | No provider registered under the requested id |
| `AuthException.notSignedIn()` | `not_signed_in` | No signed-in session exists |

The `toString()` override renders as `AuthException(<code>): <message>`, so logs always lead with the stable code. This is the seam that makes the whole library *recoverable*: the difference between a security liability and a session library is whether a failed refresh surfaces as a typed, catchable `refresh_failed` or silently falls back to a stale token — and the port guarantees the former.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L44-L60)

## The Optional Superpower: CredentialStreamProvider

Not every provider can push a live credential; some only answer one-shot `signIn` calls. Rather than bloating the core contract, the port defines a **separate, optional capability** — `CredentialStreamProvider` — that a provider implements *in addition to* `AuthProvider` when it can drive a long-lived token-exchange flow. It exposes a single `credentialStream` getter: a broadcast stream whose first emission is the current credential (or `null` if signed out) and whose subsequent emissions are every change as it happens.

The design is intentionally probe-based. Consumers don't assume the capability exists; they check for it at runtime, as the doc comment demonstrates:

```dart
if (provider is CredentialStreamProvider) {
  provider.credentialStream.listen(exchange);
}
```

This keeps the core `AuthProvider` contract tiny (five members) while letting advanced backends — like the Firebase adapter, which implements both interfaces — opt into streaming without forcing every password server to fake a stream. The storefront token-exchange flow that consumes this capability is detailed in [CredentialStreamProvider and the Storefront Token-Exchange Flow](21-credentialstreamprovider-and-the-storefront-token-exchange-flow).

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L64-L86), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L31)

## Who Implements the Port

The port's real power becomes visible when you line up its implementers. Every identity backend in the family — first-party adapters, the Firebase integration, and even the test doubles — speaks the identical five-member contract, which is why they are interchangeable inside one `AuthService`.

| Implementer | Package | `kind` | Notes |
| --- | --- | --- | --- |
| `FirebaseAuthProvider` | `zuraffa_auth` | `anonymous` / `oauth` | Also implements `CredentialStreamProvider` |
| `AndroidCredentialAuthProvider` | `zuraffa_auth_android` | `biometric` | Credential-Manager-shaped platform sign-in |
| `IOSCredentialAuthProvider` | `zuraffa_auth_ios` | — | Apple authorization |
| `MacOSCredentialAuthProvider` | `zuraffa_auth_macos` | — | Local authorization |
| `FakePasswordProvider` / `FakeAuthProvider` | tests | `password` | Deterministic scripted doubles |

The platform adapters are covered individually in the adapter layer pages, but the pattern to notice here is structural: each is a thin class that `implements AuthProvider` and forwards the four operations to an injected channel, translating the channel's typed error into the port's vocabulary. That uniform shape is exactly what lets you swap a Firebase provider for an Android one without touching a line of app code.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L55), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L28), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L206-L251)

## Writing Your Own Provider

The best way to understand the contract is to see the smallest possible honest implementation. The test suite's `FakePasswordProvider` is exactly that — a complete, correct `AuthProvider` in a handful of lines. It declares an `id` and a `kind`, rejects a wrong secret with the typed `invalidCredentials`, returns an `AuthResult` with a real `AuthToken`, counts its `refresh` calls, and records its `signOut` revocations. Nothing about it is test-only magic; it is simply the contract fulfilled.

```dart
class FakePasswordProvider extends AuthProvider {
  @override
  String get id => 'kimi';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async {
    if (credentials.secret != 'right') {
      throw AuthException.invalidCredentials(id);   // typed failure
    }
    return AuthResult(
      token: AuthToken(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        tokenType: 'Bearer',
        expiresAt: 1_050_000,
        scope: null,
      ),
      subject: 'user-${credentials.identifier}',
      email: '${credentials.identifier}@example.com',
    );
  }

  @override
  Future<AuthToken> refresh(AuthToken token) async { /* returns a fresh token */ }

  @override
  Future<void> signOut(AuthToken token) async { /* records the revocation */ }
}
```

If you can write the body above, you can write a provider against any backend — the only thing that changes is what fills the `AuthResult` and `AuthToken`. To see how such a provider is registered and driven end to end, follow the lifecycle walkthrough in [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out).

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L206-L251), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L390-L438)

## Where to Go Next

You now hold the vocabulary of the port: `AuthCredentials` in, `AuthResult` out, `AuthToken` as the currency, `AuthProviderKind` as the label, `AuthException` as the typed failure, and `CredentialStreamProvider` as the optional streaming capability. The natural next step is to see how a service consumes this contract — how it registers providers by `id`, delegates `signIn`, and reacts to the typed failures. Continue to [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out). If you are curious how the generated `AuthToken` and its siblings are produced, read [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow). And to watch a real backend fulfill the port, jump to [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](18-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch).