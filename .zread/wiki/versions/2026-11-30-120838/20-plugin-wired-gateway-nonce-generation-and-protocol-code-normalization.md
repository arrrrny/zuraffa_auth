The `FirebasePluginsGateway` is the single, deliberately walled-off region of the entire `zuraffa_auth` family that is permitted to import `firebase_auth`, `google_sign_in`, and `sign_in_with_apple`. Everything above it — the `FirebaseAuthProvider` on the port, the `FirebaseAuthChannel` envelope, and the consuming application — speaks only in method-name strings and `Map<String, Object?>` payloads. This page dissects the two most subtle responsibilities that live inside that wall: the cryptographically secure **nonce generation** that binds an Apple authorization to its Firebase credential, and the **protocol code normalization** that translates heterogeneous plugin exceptions into the channel's stable, typed vocabulary. The gateway's defining invariant is that it *never throws a protocol failure*: every plugin error is caught, normalized through `protocolCode`, and returned as an error payload for the channel to surface typed. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L57)

## The Gateway as the Family's Only Plugin Contact Point

The class declaration and its imports encode the architecture as a constraint: the three plugin packages appear only in this file, and the class implements `FirebaseAuthGateway`, the abstract seam defined in the core. Constructor injection with `??` fallbacks lets a test substitute in-memory doubles while production defaults to `FirebaseAuth.instance` and `GoogleSignIn.instance`, and the `channel` getter wires the gateway's own `call`/`events` seams through the envelope-and-taxonomy machinery in one expression. This is why the consuming app has zero direct plugin imports — the dependency graph terminates here. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L1-L32)

```mermaid
graph TD
    App["Consuming App<br/>(zero plugin imports)"] --> Provider["FirebaseAuthProvider<br/>(on the port)"]
    Provider -->|method string + args map| Channel["FirebaseAuthChannel<br/>envelope + taxonomy"]
    Channel -->|invoke / listen| Gateway["FirebasePluginsGateway<br/>THE plugin wall"]
    Gateway --> FB["firebase_auth"]
    Gateway --> GS["google_sign_in"]
    Gateway --> SA["sign_in_with_apple"]
    Gateway -.->|protocolCode normalizes| Channel
```

The request/response seam is a `switch` over the method name that dispatches to plugin flows and wraps every branch in a single `try`/`catch`; an unrecognized method returns an `unknown_method` error payload rather than throwing, and any caught exception is funneled through `_error(protocolCode(e), e.toString())`. This uniform funnel is the mechanism that guarantees the "never throws protocol failures" contract. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L34-L57)

## Nonce Generation: Binding Apple Authorization to Firebase

Apple sign-in has a specific security requirement that Google sign-in does not: to prevent replay and credential-injection attacks, the raw nonce sent to Apple must be cryptographically random, and the *hashed* nonce registered with Firebase must be derived from that same raw value. The `_signInWithApple` flow implements exactly this two-sided binding. It generates a raw nonce, sends `sha256.convert(utf8.encode(rawNonce)).toString()` to Apple as the `nonce`, then hands the *original* `rawNonce` to Firebase's `OAuthProvider('apple.com').credential(...)`. Firebase re-hashes the raw nonce and compares it against the hash Apple signed inside the identity token — a match proves the token was issued for this specific request. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L111-L127)

```mermaid
sequenceDiagram
    participant G as Gateway
    participant R as Random.secure()
    participant A as Apple
    participant F as Firebase
    G->>R: _generateNonce() [32 chars]
    R-->>G: rawNonce
    G->>G: sha256(utf8(rawNonce))
    G->>A: getAppleIDCredential(nonce = hash)
    A-->>G: identityToken (signed hash)
    G->>F: OAuthProvider.credential(idToken, rawNonce)
    Note over F: Firebase re-hashes rawNonce<br/>and matches signed hash
    F-->>G: fb.User
```

The generator itself, `_generateNonce`, is a study in deliberate primitives: it draws from `Random.secure()` — a cryptographically strong source, not the default `Random()` — over a 64-character URL-safe alphabet (`A–Z`, `a–z`, `0–9`, `-`, `_`) at a default length of 32. The choice of a URL-safe charset means the nonce needs no further escaping when embedded in an OAuth request, and the 32-character length yields roughly 192 bits of entropy, comfortably above the threshold for a security token. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L159-L167)

| Property | Value | Security rationale |
| --- | --- | --- |
| Random source | `Random.secure()` | Cryptographically strong; unpredictable |
| Charset | `A–Z a–z 0–9 - _` (64 chars) | URL-safe, no escaping needed |
| Default length | 32 characters | ~192 bits of entropy |
| Hash algorithm | SHA-256 (`crypto`) | Matches Firebase's expected digest |
| Raw vs. hashed | Raw to Firebase, hash to Apple | Enables Firebase-side verification |

## Protocol Code Normalization: One Vocabulary from Many Exceptions

The static `protocolCode` method is the translation layer that collapses three unrelated exception hierarchies into the channel's stable string vocabulary. It uses Dart's exhaustive `switch` expressions per exception type, applying a small set of *rewrites* (dashed Firebase codes and plugin-specific cancellations become taxonomy codes) while *preserving* everything else verbatim via the default arm. This "rewrite the known, preserve the unknown" strategy is what lets the taxonomy classify a fixed recoverable set while remaining forward-compatible with plugin codes it has never seen. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L70-L96)

```mermaid
graph LR
    E["Plugin Exception"] --> T{Type?}
    T -->|FirebaseAuthException| F["switch on error.code"]
    T -->|SignInWithAppleAuthorizationException| A["switch on error.code"]
    T -->|GoogleSignInException| G["switch on error.code"]
    T -->|anything else| P["'provider_error'"]
    F --> R["rewrite known<br/>else preserve verbatim"]
    A --> R
    G --> R
```

The normalization rules are best read as a table, because each plugin contributes its own cancellation vocabulary that must all funnel to the single `user_cancelled` code the taxonomy recognizes as recoverable. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L74-L96)

| Source exception | Original code | Normalized code | Category |
| --- | --- | --- | --- |
| `FirebaseAuthException` | `network-request-failed` | `network_request_failed` | Rewrite |
| `FirebaseAuthException` | `too-many-requests` | `too_many_requests` | Rewrite |
| `FirebaseAuthException` | `user-cancelled` | `user_cancelled` | Rewrite |
| `FirebaseAuthException` | any other | verbatim | Preserve |
| `SignInWithAppleAuthorizationException` | `AuthorizationErrorCode.canceled` | `user_cancelled` | Rewrite |
| `SignInWithAppleAuthorizationException` | other | `error.code.name` | Preserve |
| `GoogleSignInException` | `GoogleSignInExceptionCode.canceled` | `user_cancelled` | Rewrite |
| `GoogleSignInException` | other | `error.code.name` | Preserve |
| Any other object | — | `provider_error` | Fallback |

The tests pin each of these branches independently: dashed Firebase network and rate-limit codes normalize to the taxonomy, all three plugins' cancellations collapse to `user_cancelled`, an unfamiliar Firebase code like `account-exists-with-different-credential` is preserved verbatim, and a non-plugin `StateError` becomes `provider_error`. This exhaustive coverage is what makes the normalization a *contract* rather than an implementation detail. Sources: [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L197-L245)

## Payloads, Events, and the Error Envelope

Beyond the two headline responsibilities, the gateway's remaining helpers establish the payload discipline the channel depends on. `_payloadFrom` reads a `getIdTokenResult` (optionally force-refreshed) and assembles a map with `uid`, `idToken`, conditional `email`/`displayName`, and an `expiresAt` derived from `millisecondsSinceEpoch` — the shape the token-exchange flow downstream consumes. `_error` produces the canonical `{'error': {'code', 'message'}}` envelope, and the `events` seam maps `auth.idTokenChanges()` through the same `_payloadFrom`/`protocolCode` pair so the credential-change stream emits payloads and typed error payloads identically to the request path. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L59-L68)

The `_refreshToken` flow demonstrates the `no_credentials` convention: when there is no current Firebase user it returns an error payload rather than throwing, and the channel later maps that specific code to the port's `invalid_credentials`. This keeps the gateway's "return, never throw" contract intact even for the absence-of-state case. Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L129-L135)

| Helper | Responsibility | Failure style |
| --- | --- | --- |
| `call` | Method dispatch over 5 methods | Returns error payload, never throws |
| `events` | `idTokenChanges` → payload stream | Emits typed error payload |
| `_signInWithGoogle` | Google token → Firebase credential | Throws internally, caught by `call` |
| `_signInWithApple` | Nonce + SHA-256 → Apple → Firebase | Throws internally, caught by `call` |
| `_refreshToken` | Force-refresh current user | Returns `no_credentials` payload |
| `_payloadFrom` | Assemble uid/token/email/expiry map | Returns `null` for no user |
| `protocolCode` | Normalize plugin exceptions | Pure, total function |

## Where This Sits in the Larger Design

The gateway is intentionally the *bottom* of the Firebase stack: the abstract `FirebaseAuthGateway` seam it implements lives in the core and is fully implementable in memory, which is why every provider behavior is testable without a live Firebase project. The channel that wraps this gateway's seams, the taxonomy that classifies the normalized codes, and the provider that dispatches methods are each documented elsewhere and deliberately excluded here to keep this page focused on the plugin wall itself. Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31)

To continue the architectural tour, read [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events) for the abstract contract this class implements, then [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) for how error payloads become typed exceptions, and [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables) for how the normalized codes are classified. The downstream consumer of these payloads is covered in [CredentialStreamProvider and the Storefront Token-Exchange Flow](21-credentialstreamprovider-and-the-storefront-token-exchange-flow), and the guarantee that this wall keeps plugins out of the app is proven in [Firebase Real-Project Setup and Zero-Plugin-Import Guarantee](22-firebase-real-project-setup-and-zero-plugin-import-guarantee).