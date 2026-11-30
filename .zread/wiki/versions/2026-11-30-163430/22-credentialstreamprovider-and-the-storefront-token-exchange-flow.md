This page dissects the second capability the Firebase adapter carries on the `AuthProvider` port: `CredentialStreamProvider`, the long-lived credential feed a storefront backend consumes to mint its own session. Where the request/response surface (`signIn`/`refresh`/`signOut`) answers a single question once, the credential stream answers a standing question — *"what is the current identity, and when does it change?"* — and it is deliberately modeled as a **separate capability** so that providers without an exchange flow (password servers, local authorization) never carry it. We will trace the contract from its abstract declaration, through `FirebaseAuthProvider`'s `Stream.multi` implementation and the snapshot-mapping rules, into the current-first emission that makes an offline-mode re-subscription safe, and finally into the consumer side where a vendure-style storefront exchanges the short-lived identity token for its own session.

## The Capability Split: Two Interfaces, One Adapter

The foundational design decision is that `CredentialStreamProvider` is **not** a sub-interface of `AuthProvider` — it is a peer capability that a provider *may* implement. `AuthProvider` covers the request/response lifecycle (sign-in, refresh, best-effort sign-out); `CredentialStreamProvider` adds exactly one member, `credentialStream`, a broadcast stream of `AuthResult?`. Consumers probe for the capability at runtime rather than assuming it, which keeps password and local-authorization providers free of an exchange contract they cannot honor.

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
        +credentialStream Stream~AuthResult?~
    }
    class FirebaseAuthProvider {
        +FirebaseAuthGateway gateway
        +FirebaseSignInMethod method
        +String id
        +signIn(AuthCredentials) Future~AuthResult~
        +refresh(AuthToken) Future~AuthToken~
        +signOut(AuthToken) Future~void~
        +credentialStream Stream~AuthResult?~
    }
    AuthProvider <|.. FirebaseAuthProvider
    CredentialStreamProvider <|.. FirebaseAuthProvider
```

The following table contrasts the two contracts along the axes that matter to an exchange consumer.

| Dimension | `AuthProvider` | `CredentialStreamProvider` |
| --- | --- | --- |
| Interaction model | Request/response (one call, one answer) | Long-lived subscription (current value + deltas) |
| Member surface | `signIn`, `refresh`, `signOut` | `credentialStream` only |
| Identity token role | Returned once per call as `AuthToken.accessToken` | Pushed continuously as `AuthResult.token.accessToken` |
| Signed-out signal | Typed `AuthException` on rejection | A `null` stream element |
| Who implements it | Every provider | Only exchange-capable providers (Firebase) |

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L86), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L48)

## The Contract: What `credentialStream` Promises

The abstract declaration carries the entire semantic contract in its doc comment, and it is worth reading precisely because every implementation and test is measured against it. The stream is a **broadcast** stream of `AuthResult?` with three guarantees: the *current* credential arrives on subscription; *every subsequent change* arrives as it happens; and a `null` element means *signed-out*. For exchange flows the contract fixes the mapping — the identity token is the result token's `accessToken` (the short-lived JWT the backend verifies) and `subject` is the provider-assigned user id.

The capability is intentionally documented as *separate* from `AuthProvider` with the exact probe a consumer uses, which is the idiom the storefront exchange follows: `if (provider is CredentialStreamProvider) { provider.credentialStream.listen(exchange); }`. This is the seam that keeps the port honest — a provider that cannot drive an exchange simply does not satisfy the `is` check, and the consumer degrades gracefully instead of failing.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86), [spec.md](specs/007-firebase-auth-provider/spec.md#L70-L78)

## Implementation: A `Stream.multi` Over the Gateway Event Seam

`FirebaseAuthProvider` satisfies the capability by implementing `credentialStream` as a `Stream.multi` that subscribes to the gateway's `credentialChanges` event seam and forwards each event through a snapshot mapper. The `Stream.multi` factory is chosen for a specific reason: it gives the provider control over the subscription lifecycle (`controller.onCancel = () => sub.cancel()`) so that cancelling the consumer's subscription tears down the underlying gateway subscription — no leaked listeners when the storefront exchange disconnects.

The critical design note is what the implementation deliberately does **not** do: it adds *no manual replay* on top of the gateway protocol. The plugins gateway wraps firebase_auth's `idTokenChanges`, which fires the current user on listen, so the current credential is delivered by the gateway itself as its first emission. A re-subscribing consumer — the exchange coming back after offline mode — therefore receives the current credential exactly once, never twice.

```mermaid
flowchart LR
    A[gateway.events credentialChanges] --> B{event type}
    B -->|null| C[emit null = signed out]
    B -->|Map| D[_snapshotFrom]
    B -->|other| E[addError typed malformed_response]
    D -->|uid + idToken present| F[emit AuthResult]
    D -->|uid or idToken missing| C
    D -->|throws| E
    F --> G[controller.add]
    C --> G
```

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L27-L30)

## Snapshot Mapping: The Signed-Out Decision Table

The `_snapshotFrom` mapper is where the wire payload becomes a typed domain value, and its branching encodes the entire signed-out policy. The rule is compact but has four distinct outcomes, and each is verified by a dedicated test. Note that the mapper *throws* a typed `FirebaseAuthException` for a structurally malformed (non-map) event, but the `Stream.multi` data handler catches that throw and re-surfaces it via `controller.addError` — a throw from a data handler would otherwise escape as an unhandled zone error and kill the stream instead of reaching the consumer's `onError`.

| Incoming event | Condition | Stream outcome |
| --- | --- | --- |
| `null` | Signed-out signal | `null` element |
| `Map` with `uid` **and** `idToken` (both `String`) | Valid credential | `AuthResult` with `subject = uid`, `accessToken = idToken` |
| `Map` missing `uid` **or** `idToken` | Incomplete credential | `null` element (treated as signed-out) |
| Non-map (e.g. a `String`) | Malformed | Typed `FirebaseAuthException('malformed_response')` via `onError` |

The "incomplete credential is signed-out" branch is the subtle one: a payload carrying only `{uid}` or only `{idToken}` is not an error — it is the absence of a usable credential, so it collapses to `null` exactly like an explicit sign-out. This is the same shape `vendure_client`-style consumers branch on, which is why the mapper treats a partial payload as signed-out rather than surfacing a spurious error.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L176-L189)

## The Current-First Emission and Safe Re-Subscription

The most consequential behavior for the exchange flow is the **current-first emission** and the guarantee that a re-subscribing listener receives the current credential *exactly once*. This is a collaboration between two layers: the gateway's `events` implementation fires the current user on listen (mirroring `idTokenChanges`), and the provider adds no replay of its own. The test double models this with a `replayCurrentFirst` flag that replays the last event to a fresh listener before live events — and the corresponding test asserts the second subscriber's list has length one, not two.

The practical payoff is the offline-mode scenario. When a storefront exchange loses connectivity and later re-subscribes, it must not wait cold for the next token rotation, and it must not process the same credential twice (which would trigger a duplicate exchange). The current-first contract delivers the current credential immediately and only once, so the exchange re-establishes the storefront session deterministically.

```mermaid
sequenceDiagram
    participant Exchange
    participant Provider as FirebaseAuthProvider
    participant Gateway
    participant FB as firebase_auth
    Exchange->>Provider: credentialStream.listen (re-subscribe)
    Provider->>Gateway: events('credentialChanges')
    Gateway->>FB: idTokenChanges() listen
    FB-->>Gateway: current user (fires on listen)
    Gateway-->>Provider: {uid, idToken, ...}
    Provider-->>Exchange: AuthResult (exactly once)
    Note over Exchange,Provider: no provider-side replay — no duplicate
```

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L59-L68), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L191-L222)

## The Storefront Token-Exchange Flow

The consumer side is the reason the capability exists. A vendure-style storefront backend does not trust a client-held session; it accepts the provider's **short-lived identity token** and exchanges it for its own session. The `credentialStream` is the feed that keeps that exchange current: the consumer subscribes once and, on every non-`null` credential, takes `credential.token.accessToken` as the identity token and `credential.subject` as the Firebase uid, then performs the exchange. A `null` element is the sign-out signal that lets the consumer drop the storefront session.

The end-to-end sequence below shows how a sign-in, a token refresh, and a sign-out each propagate from the plugin layer through the gateway and provider to the exchange consumer, with no Firebase type ever crossing the port boundary — the identity token is always the result token's `accessToken`, and the subject is always the provider user id.

```mermaid
sequenceDiagram
    participant User
    participant App as AuthService
    participant Provider as FirebaseAuthProvider
    participant Gateway
    participant Exchange as Storefront Exchange
    participant Backend as Storefront Backend

    User->>App: signIn('firebase-google')
    App->>Provider: signIn(credentials)
    Provider->>Gateway: call('signInWithGoogle')
    Gateway-->>Provider: {uid, idToken, ...}
    Provider-->>App: AuthResult (persisted session)
    Gateway-->>Exchange: credentialChanges (current-first)
    Exchange->>Backend: exchange(idToken=accessToken, subject=uid)
    Backend-->>Exchange: storefront session
    Note over Gateway,Exchange: refresh → new idToken → re-exchange
    Note over Gateway,Exchange: sign-out → null element → drop session
```

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L30-L58), [spec.md](specs/007-firebase-auth-provider/spec.md#L11-L27), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L78-L86)

## Error Surfacing on the Stream

Because the stream is long-lived, error handling is part of the contract rather than an afterthought. Two error paths exist and both are verified. A malformed (non-map) event is caught in the data handler and surfaced through `controller.addError` as a non-recoverable `FirebaseAuthException('malformed_response')` — never a zone error that would silently stop the stream. A stream-level error from the gateway (for example a typed `network_request_failed` produced by the channel's taxonomy) is forwarded verbatim via `onError: controller.addError`, so the consumer's `onError` receives the typed, correctly-recoverable exception rather than a swallowed failure. This mirrors the request/response side's discipline: the exchange consumer always sees typed failures, never raw plugin exceptions.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L121-L134), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L224-L273)

## Wiring: One Gateway, Three Streams

At the composition root, `registerFirebaseAuthDependencies` builds the three method instances (`firebase-anonymous`, `firebase-google`, `firebase-apple`) over a single shared gateway, and the test asserts that *every* registered provider satisfies `CredentialStreamProvider` — the exchange flow can consume the stream from whichever instance the app signs in with. Because all three instances share one gateway and thus one `idTokenChanges` source, they share one credential stream; the exchange does not care which method produced the identity, only that the current credential arrives current-first and exactly once.

| Registered id | Kind | Implements `CredentialStreamProvider` |
| --- | --- | --- |
| `firebase-anonymous` | `anonymous` | yes |
| `firebase-google` | `oauth` | yes |
| `firebase-apple` | `oauth` | yes |

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L272)

## Where to Go Next

Having followed the credential stream from contract to exchange, continue with the surrounding Firebase material to complete the picture: [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) covers the request/response half of the same class; [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events) documents the `call`/`events` seam this stream rides on; [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization) shows how `idTokenChanges` is wired to the real plugins; and [Real-Project Firebase Setup and the Zero-Plugin-Import Guarantee](23-real-project-firebase-setup-and-the-zero-plugin-import-guarantee) covers the setup preconditions. For the port contract itself, see [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures); for the registration mechanics, see [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract).