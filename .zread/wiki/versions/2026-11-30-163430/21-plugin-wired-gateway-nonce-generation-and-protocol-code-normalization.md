The `FirebasePluginsGateway` is the federated package's one and only bridge to the real Firebase runtime — the single file in the entire family that imports `firebase_auth`, `google_sign_in`, and `sign_in_with_apple`. This page dissects that bridge for advanced developers: how it wires the abstract [gateway seam](20-the-gateway-seam-request-response-calls-and-credential-change-events) to live plugins, how it generates the cryptographically secure double-nonce that Apple sign-in demands, and how it normalizes three incompatible plugin error vocabularies into the channel's protocol codes before a single typed failure ever surfaces. The consuming app, by design, never sees any of it.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L20), [spec.md](specs/007-firebase-auth-provider/spec.md#L23-L27)

## The Containment Boundary: One File, Three Plugins

The gateway's doc comment states its architectural contract explicitly: it is the *only* place in the family that touches the three Firebase plugins, because the plugins are implementation details of the provider and the consuming app must end with zero direct imports of any of them. This is a deliberate **drift-containment strategy** — the spec's risk register notes that plugin API drift (google_sign_in 7.x, sign_in_with_apple 8.x) is contained precisely because only this file imports them, with the wire protocol documented in the package README instead of leaking plugin types across the boundary. The constructor follows the same philosophy: `fb.FirebaseAuth` and `GoogleSignIn` are injectable with `.instance` defaults, so tests substitute doubles without a live Firebase project, and production wiring stays a one-liner. One precondition is non-negotiable and documented at the class level: `Firebase.initializeApp()` must run before first use, since the defaults resolve plugin singletons eagerly.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L27), [spec.md](specs/007-firebase-auth-provider/spec.md#L140-L147), [pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L1-L20)

The wiring topology below shows how the pieces registered by the composition root actually chain together. The provider — pure Dart, in the app-facing package — only ever sees the `FirebaseAuthGateway` seam; the object registered under that seam is the `FirebaseAuthChannel`, whose `invoke`/`listen` callbacks delegate straight into the plugins gateway's `call`/`events`. Every request therefore passes through the channel's timeout-and-decode envelope *before* reaching a plugin, and every plugin error passes back through the channel's taxonomy *after* normalization.

```mermaid
flowchart LR
    subgraph App["Consuming app — zero plugin imports"]
        AS[AuthService] --> FP[FirebaseAuthProvider]
    end
    subgraph Core["zuraffa_auth — pure Dart"]
        FP -->|call / events| SEAM{{"FirebaseAuthGateway seam"}}
    end
    subgraph Fed["zuraffa_auth_firebase — federated"]
        SEAM --> CH["FirebaseAuthChannel<br/>timeout · decode · taxonomy"]
        CH -->|invoke / listen| PG["FirebasePluginsGateway"]
        PG --> FA[firebase_auth]
        PG --> GS[google_sign_in]
        PG --> SA[sign_in_with_apple]
    end
```

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L29-L32), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L30-L39), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L9-L15)

## The Request/Response Contract: The Gateway Never Throws

The `call` method is a five-arm switch over the protocol's method names, and its most important property is negative: **the gateway never throws protocol failures**. Every plugin error — from any of the three plugins, in any flow — is caught by a single `catch` and converted into an error *payload* of the shape `{'error': {'code', 'message}}`, where the code comes from `protocolCode(e)` (covered below) and the message is the plugin's own `toString()`. An unrecognized method name is not an exception either; it returns an `unknown_method` error payload through the same channel. This payload discipline is what lets the channel envelope stay dumb: it decodes a map, inspects the `error` key, and throws the adapter's typed `FirebaseAuthException` — the gateway's job is only to guarantee that *something decodable* always comes back.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L17-L20), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L34-L57), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L31-L39)

| `call` method | Plugin flow behind it | Success payload | Failure path |
| --- | --- | --- | --- |
| `signInAnonymously` | `auth.signInAnonymously()` | `{uid, idToken, email?, displayName?, expiresAt?}` | catch → normalized error payload |
| `signInWithGoogle` | `google.authenticate()` → `signInWithCredential` | same payload | catch → normalized error payload |
| `signInWithApple` | nonce + `getAppleIDCredential` → `signInWithCredential` | same payload | catch → normalized error payload |
| `refreshToken` | `user.getIdTokenResult(forceRefresh: true)` | `{uid, idToken, expiresAt?}` | `no_credentials` payload when `currentUser == null` |
| `signOut` | `auth.signOut()` | `{'signedOut': true}` | catch → normalized error payload |

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L40-L53), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L129-L135), [README.md](packages/zuraffa_auth_firebase/README.md#L60-L74)

Note the one asymmetry in the table: `refreshToken` is the only method that inspects `args` — it reads nothing from them but the flow itself is arg-free, while the refresh *payload* is built from `auth.currentUser` with `forceRefresh: true`. The sign-in arms ignore `args` entirely at this layer; the provider merges `AuthCredentials.extras` into the args for protocol conformance, but the plugin-wired implementation generates everything it needs (notably the Apple nonce) internally.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L40-L48), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L70)

## Nonce Generation: The Apple Double-Nonce Protocol

Apple sign-in is the only flow that requires cryptographic material, and the gateway implements the Firebase-recommended **double-nonce** pattern in `_signInWithApple`. The raw nonce is generated locally by `_generateNonce`: 32 characters drawn from a 64-character URL-safe alphabet (`A–Z`, `a–z`, `0–9`, `-`, `_`) using `Random.secure()` — a cryptographically strong source, not the default `Random()` — and joined into a plain string. The SHA-256 hash of that raw nonce (hex-encoded via `dart:convert`) is what Apple receives, while the *raw* nonce travels to Firebase alongside the identity token. This split is the whole point: Apple signs the hash, and Firebase — which holds the raw nonce — can recompute the hash and verify the credential is genuine and freshly minted by this app, defeating replay and forged-authorization attacks.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L111-L119), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L159-L167)

```mermaid
sequenceDiagram
    participant P as FirebaseAuthProvider
    participant G as FirebasePluginsGateway
    participant R as Random.secure()
    participant A as sign_in_with_apple
    participant F as firebase_auth
    P->>G: call('signInWithApple', args)
    G->>R: 32 chars from the 64-char URL-safe alphabet
    R-->>G: rawNonce
    G->>G: sha256(utf8(rawNonce)).toString() — hex digest
    G->>A: getAppleIDCredential(nonce: hash,<br/>scopes: fullName + email)
    A-->>G: identityToken + authorizationCode
    G->>F: OAuthProvider('apple.com').credential(<br/>idToken, accessToken: code, rawNonce)
    F-->>G: user
    G-->>P: {uid, idToken, …} payload (or normalized error)
```

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L111-L127), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L139-L153)

| Nonce form | Value | Destination | Why |
| --- | --- | --- | --- |
| Raw nonce | 32 chars, `Random.secure()`, URL-safe alphabet | `fb.OAuthProvider('apple.com').credential(rawNonce:)` | Firebase recomputes the hash to verify the Apple credential |
| Hashed nonce | `sha256(utf8(rawNonce))` hex string | `SignInWithApple.getAppleIDCredential(nonce:)` | Apple signs exactly this value into the identity token |

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L113-L125), [README.md](packages/zuraffa_auth_firebase/README.md#L94-L96)

Two further details reward attention. First, the scopes requested from Apple are exactly `fullName` and `email` — the two profile fields the payload mapping can carry through to `AuthResult`. Second, the Firebase credential is assembled with `accessToken: apple.authorizationCode` — the authorization *code*, not an access token, is handed to Firebase's OAuth provider, which performs the code exchange server-side; the gateway passes the plugin's fields verbatim without reinterpretation. The Google flow, by contrast, needs no nonce at all: `google.authenticate()` yields an account whose `authentication.idToken` is asserted non-null (a `StateError` is thrown otherwise) and fed to `GoogleAuthProvider.credential(idToken:)` — and that `StateError`, thrown inside the gateway's own `try`, is caught by the same catch-all and surfaces as a `provider_error` payload, exactly like any plugin failure.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L100-L109), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L54-L56)

## Protocol-Code Normalization: Three Vocabularies, One Code Space

The static `protocolCode` function is the normalization core, and it exists because the three plugins disagree on everything — exception *types*, code *spelling*, even the word for "cancelled". Firebase uses dashed lowercase codes (`network-request-failed`), Apple uses enum names (`AuthorizationErrorCode.canceled`), Google uses its own enum (`GoogleSignInExceptionCode.canceled` — note the double-L spelling). `protocolCode` collapses all of them into the channel's snake_case vocabulary through a `switch` expression per exception family, with two deliberate default behaviors: **plugin cancellations from any family collapse to `user_cancelled`**, and **everything else is preserved verbatim** — an unrecognized Firebase code like `account-exists-with-different-credential` passes through unchanged rather than being flattened into a generic failure. A non-plugin object (a plain `StateError`, a programming error) falls through all three type checks to the final catch-all, `provider_error`.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L70-L96)

| Plugin exception | Plugin code | Normalized protocol code |
| --- | --- | --- |
| `fb.FirebaseAuthException` | `network-request-failed` | `network_request_failed` |
| `fb.FirebaseAuthException` | `too-many-requests` | `too_many_requests` |
| `fb.FirebaseAuthException` | `user-cancelled` | `user_cancelled` |
| `fb.FirebaseAuthException` | anything else | preserved verbatim |
| `SignInWithAppleAuthorizationException` | `AuthorizationErrorCode.canceled` | `user_cancelled` |
| `SignInWithAppleAuthorizationException` | anything else | `error.code.name` |
| `GoogleSignInException` | `GoogleSignInExceptionCode.canceled` | `user_cancelled` |
| `GoogleSignInException` | anything else | `error.code.name` |
| any other object | — | `provider_error` |

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L74-L96), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L197-L245)

Normalization is only *half* of the failure pipeline, and the division of labor is precise. The **gateway** translates plugin exceptions into protocol codes (this section). The **channel** then classifies those codes: `recoverableCodes` — `user_cancelled`, `network_request_failed`, `too_many_requests` — become recoverable typed failures, everything else (including verbatim provider codes) becomes non-recoverable, and the envelope's core rule maps `no_credentials` to the port-level `AuthException('invalid_credentials')` *before* the taxonomy is consulted. The result is that a plugin-specific code like `web-context-cancelled` surfaces as a `FirebaseAuthException` with that exact code and `recoverable: false` — diagnosed precisely, never swallowed, never raw.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L11-L18), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L83-L101), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L130-L143)

## Payload Shaping and the Event Seam

Success flows converge on `_payloadFrom`, the single shaping function for both request responses and stream events. It maps a `fb.User` into the protocol's payload map: `uid` and `idToken` unconditionally, `email` and `displayName` only when present, and `expiresAt` as **milliseconds since epoch** derived from the token result's `expirationTime` — the unit the core's `AuthToken` and the `AuthService` refresh window consume. A `null` user short-circuits to `null`, which the channel decodes as "no payload" and the provider's `_invoke` converts to a typed `empty_response` failure. The event seam, `events`, wraps `auth.idTokenChanges()` in an `asyncMap`: the current user fires on listen (giving the credential stream its current-on-subscribe property for free), a `null` user maps to a `null` event (signed-out), and any error inside the mapping is normalized through the same `protocolCode` into an error payload — the stream, like `call`, never leaks a raw plugin exception.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L59-L68), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L139-L153), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L140-L153)

## Wiring the Gateway — and the Unwired Default

The gateway exposes its channel through a convenience getter: `FirebasePluginsGateway().channel` returns a `FirebaseAuthChannel` whose `invoke`/`listen` are the gateway's own `call`/`events`, making it the recommended registration argument. The composition root registers three `FirebaseAuthProvider` instances — anonymous, Google, Apple — all sharing that one gateway, and it tolerates a missing gateway through `_UnwiredFirebaseGateway`: a null-object implementation whose every call and event fails typed with `channel_not_wired`, mirroring the sibling adapters. The unwired default is what makes the "wire it before use" contract enforceable at runtime rather than a null-pointer hazard.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L29-L32), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54)

## Verifying the Boundary Without a Live Firebase Project

Because the gateway's *protocol* behavior is pure data transformation, the test suite never instantiates a real plugin. The channel tests drive scripted `invoke`/`listen` seams — maps of canned responses, thrown errors, and deliberately hanging methods — and exercise `protocolCode` directly as a static function: Firebase's dashed codes normalize, all three plugin cancellations collapse to `user_cancelled`, unknown codes survive verbatim, and a `StateError` yields `provider_error`. The TDD verification record confirms the federated suite ran 16 tests green with `flutter analyze` clean, with FR-008 (envelope, taxonomy, composition) fully covered over the scripted seams — no Firebase project anywhere. The one seam that *is* tested against real plugin types is `protocolCode` itself, constructed from genuine `fb.FirebaseAuthException`, `SignInWithAppleAuthorizationException`, and `GoogleSignInException` instances — the normalization table above is verified against the actual exception classes, not mocks of them.

Sources: [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L197-L245), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L295-L331), [verification.md](specs/007-firebase-auth-provider/tdd/verification.md#L27-L34), [verification.md](specs/007-firebase-auth-provider/tdd/verification.md#L46-L49)

## Where to Go Next

The seam this gateway implements is specified abstractly in [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events) — read that first if you need the port-side contract. For what the normalized credential stream *feeds*, continue to [CredentialStreamProvider and the Storefront Token-Exchange Flow](22-credentialstreamprovider-and-the-storefront-token-exchange-flow); for the Firebase project, SHA fingerprints, and Apple entitlement setup this gateway assumes, see [Real-Project Firebase Setup and the Zero-Plugin-Import Guarantee](23-real-project-firebase-setup-and-the-zero-plugin-import-guarantee). The recoverability classification that consumes these normalized codes is tabulated as pure data in [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables), and the scripted-seam testing philosophy behind the verification story is expanded in [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).