`FirebaseAuthProvider` is the family's fourth adapter, and the only one that lives in the **app-facing pure-Dart package** rather than in a platform package. It implements the existing `AuthProvider` port three times over — anonymous, Google, Apple — by dispatching a single method name across an injected `FirebaseAuthGateway` seam, and it adds one deliberate port extension: `CredentialStreamProvider`, the credential-change capability a storefront token exchange consumes. Everything an intermediate developer needs in order to reason about this class is therefore twofold: how one instance maps a `FirebaseSignInMethod` onto a gateway call and back onto typed domain entities, and how three such instances coexist inside one `AuthService` without stepping on each other. The plugin plumbing behind the seam is deliberately out of scope here; it belongs to [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events) and [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization).

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L10-L31), [spec.md](specs/007-firebase-auth-provider/spec.md#L54-L70)

## One Class, Three Methods: the Dispatch Table

The design decision that shapes everything else is **one instance signs in with one method**. The constructor takes a required `gateway`, an optional `method` defaulting to `FirebaseSignInMethod.anonymous`, and an optional `id` that defaults to `'firebase-${method.name}'`. That default id is not cosmetic: it is the mechanism that lets three instances register into the same `AuthService`, which keys providers by id in a map literal. Override `id` only when you need a name the default scheme cannot express. Alongside the two fields, the class exposes a derived `kind` — `AuthProviderKind.anonymous` for the anonymous method, `AuthProviderKind.oauth` for both Google and Apple — computed by a `switch` expression rather than stored, so the kind can never drift out of sync with the method.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L55), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

The dispatch itself is a static const table from method to gateway method name, so the mapping is data rather than control flow and can be read at a glance. `signIn` performs a single table lookup, spreads `credentials.extras` into the request args, and hands the call to the shared `_invoke` helper. Note what is *absent*: `identifier` and `secret` are never transmitted. For these three methods the sign-in identity is chosen by the plugin flow — the Google or Apple account picker, or the anonymous server-side call — so only provider-specific extras such as nonces and scopes travel through the port. An app consequently calls `signIn('firebase-google', const AuthCredentials(identifier: '', secret: ''))`, and the empty strings are honest rather than a workaround.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L57-L70), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L18-L30)

```mermaid
flowchart LR
    subgraph Port["zuraffa_auth (pure Dart)"]
        P["FirebaseAuthProvider<br/>method = anonymous | google | apple"]
        T["_signInMethods table"]
        G["FirebaseAuthGateway<br/>(abstract seam)"]
    end
    subgraph Federated["zuraffa_auth_firebase"]
        C["FirebaseAuthChannel<br/>envelope + taxonomy"]
        W["FirebasePluginsGateway<br/>firebase_auth / google_sign_in / apple"]
    end
    P -->|"lookup method name"| T
    T -->|"call(name, extras)"| G
    G -.->|"implemented by"| C
    C -->|"invoke / listen"| W
```

| `FirebaseSignInMethod` | Gateway `call` method | Reported `kind` | Default `id` |
| --- | --- | --- | --- |
| `anonymous` | `signInAnonymously` | `AuthProviderKind.anonymous` | `firebase-anonymous` |
| `google` | `signInWithGoogle` | `AuthProviderKind.oauth` | `firebase-google` |
| `apple` | `signInWithApple` | `AuthProviderKind.oauth` | `firebase-apple` |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L50-L61), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L1-L4)

## Anatomy of a Sign-In: Payload In, Typed Result Out

A successful sign-in is a decode in one direction and a validation in the other. The gateway returns an untyped `Map<String, Object?>?`; `_invoke` rejects the null payload with a non-recoverable `FirebaseAuthException('empty_response', …)`, and `_string` then insists that `uid` and `idToken` are present, non-empty strings — a payload missing either becomes a non-recoverable `malformed_response` naming the absent key. Only after those two guards does the provider assemble the domain result, mapping `idToken` onto `AuthToken.accessToken`, defaulting `tokenType` to `'Bearer'`, and carrying `expiresAt`, `scope`, `displayName`, and `email` through when present. No Firebase type appears anywhere in this path; the boundary is a plain map on the way in and the port's own `AuthResult` on the way out.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L71-L84), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L140-L153), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L183-L193)

```mermaid
sequenceDiagram
    participant App
    participant P as FirebaseAuthProvider
    participant G as FirebaseAuthGateway
    App->>P: signIn(AuthCredentials(extras: {nonce}))
    P->>P: _signInMethods[method]
    P->>G: call("signInWithApple", extras)
    G-->>P: {uid, idToken, email?, expiresAt?}
    P->>P: _invoke (null → empty_response)
    P->>P: _string(uid), _string(idToken)
    P-->>App: AuthResult(token, subject, email)
```

The reason this validation lives in the provider rather than the channel is a separation of concerns that holds across the whole adapter: the channel owns transport decoding and error taxonomy, while the provider owns the *meaning* of a payload for the port contract. Both layers throw the same `FirebaseAuthException` type, so a caller catches one failure shape regardless of which layer detected the problem, and the `recoverable` flag is set conservatively at both — `false` for anything structural, `true` only for the taxonomy codes classified as expected. The exception type itself carries just `code`, `message`, and `recoverable`, which is what makes it usable as pure data in a `switch`.

Sources: [firebase_auth_exception.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_exception.dart#L1-L26), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L144-L152)

## The Token Lifecycle: Forced Refresh and Best-Effort Revocation

`refresh` is the port's second obligation and the one the auto-refresh window exercises. It serializes the *current* token's fields — `accessToken`, `refreshToken`, `tokenType`, `expiresAt`, `scope` — adds `forceRefresh: true`, calls the gateway's `refreshToken`, and decodes the reply into a fresh `AuthToken` using the same `idToken` → `accessToken` mapping as sign-in. The forced flag matters because Firebase caches ID tokens; without it a refresh could return the very token that is about to expire. When the refresh is rejected because nobody is signed in, the failure arrives already typed as the port's `AuthException.invalidCredentials` — the provider does not translate it, it propagates untouched, which is exactly what `AuthService` needs in order to surface `refresh_failed` semantics to the app.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L86-L103), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L56-L62)

`signOut` inverts the error policy entirely. The port declares it best-effort and never throwing, and the implementation honours that literally: the gateway call sits inside a bare `try` with an empty `catch (_)`, so a typed failure, a transport failure, and a `channel_not_wired` failure are all equally swallowed. This is not sloppiness — `AuthService.signOut` clears the persisted session after calling the provider, and a revocation failure must never leave a user stuck in a signed-in UI state. The test suite pins the behaviour by scripting a throwing `signOut` and asserting the call happened and nothing escaped.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L105-L112), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L70-L80), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L318-L329)

| Operation | Gateway method | Extra args | Failure policy |
| --- | --- | --- | --- |
| `signIn` | `signInAnonymously` / `signInWithGoogle` / `signInWithApple` | `credentials.extras` only | typed, propagates (`empty_response`, `malformed_response`) |
| `refresh` | `refreshToken` | current token fields + `forceRefresh: true` | typed, propagates (`invalid_credentials` from the channel) |
| `signOut` | `signOut` | `accessToken` | **swallowed** — never throws |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L112), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L20-L31)

## The Second Interface: `CredentialStreamProvider`

The class declaration implements two interfaces, and the second one is the port extension this adapter introduces. `CredentialStreamProvider` is deliberately kept separate from `AuthProvider` — password servers and local-authorization providers do not carry it — and consumers probe for it with an `is` check before subscribing. The contract is a broadcast stream of `AuthResult?` where the current credential arrives on subscription, every later change arrives as it happens, and a `null` element means signed-out. For exchange flows the identity token is `AuthResult.token.accessToken` and `AuthResult.subject` is the provider-assigned user id.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L31), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86)

The implementation is a `Stream.multi` that subscribes to the gateway's `credentialChanges` event and pipes `onCancel` straight through, with one important omission: **no manual replay on top of the gateway protocol**. The gateway's `events` already delivers the current credential as its first emission, so a re-subscribing consumer — the token exchange returning from offline mode — receives the current credential exactly once. Adding a cached snapshot in the provider would deliver it twice, which is why the source comments the decision so heavily and why the test suite flips a `replayCurrentFirst` flag on the double to prove the provider does not double-deliver.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L121), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L191-L222)

```mermaid
flowchart TD
    A["gateway.events('credentialChanges')"] --> B{"event is null?"}
    B -->|"yes"| C["emit null → signed-out"]
    B -->|"no"| D{"event is a Map?"}
    D -->|"no"| E["addError(malformed_response)"]
    D -->|"yes"| F{"uid and idToken<br/>both Strings?"}
    F -->|"no"| C
    F -->|"yes"| G["emit AuthResult snapshot"]
    H["gateway stream error"] -->|"onError"| I["addError typed, forwarded"]
```

Snapshot decoding is `_snapshotFrom`, and it encodes the consumer contract in three branches: a null event is signed-out, a non-map event throws a non-recoverable `malformed_response`, and a map missing a string `uid` or `idToken` is *also* signed-out rather than an error. That last branch is a small but consequential asymmetry with `signIn`, where a missing `uid` is a hard failure: on the stream, a partially populated credential is indistinguishable from no credential, and the exchange consumer's `if (credential == null) return;` handles it uniformly.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L176-L189)

One subtlety is worth internalizing because it is easy to get wrong when writing a custom gateway. The `try`/`catch` around `_snapshotFrom` exists because a throw from a stream's data handler escapes as an unhandled zone error and *kills the stream* instead of reaching the consumer's `onError`. By catching and re-adding through `controller.addError`, the provider guarantees that malformed events surface typed on the stream while the subscription stays alive.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L121-L135), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L224-L246)

## Failure Surfaces the Provider Owns

Because the provider sits between two layers that both throw `FirebaseAuthException`, it helps to be explicit about which failures originate where. The table below is the complete set of behaviours the provider's own code contributes; the taxonomy that produces the codes arriving from the channel is documented in [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables).

| Code | Origin | `recoverable` | Trigger |
| --- | --- | --- | --- |
| `empty_response` | provider `_invoke` | `false` | gateway returned a null payload |
| `malformed_response` | provider `_string` / `_snapshotFrom` | `false` | payload lacks a non-empty `uid`/`idToken`, or a stream event is not a map |
| any gateway code | channel / taxonomy | per taxonomy | propagated untouched — never re-wrapped |
| `invalid_credentials` | channel (`no_credentials`) | — | surfaces from `refresh` as the port's `AuthException` |
| *(none)* | `signOut` | — | every failure swallowed |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L106-L112), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L140-L193), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L104-L137)

## Three Instances, One `AuthService`

Registration is where the `firebase-<method>` id scheme pays off. `registerFirebaseAuthDependencies` constructs the three instances over a **single shared gateway**, registers them as one `List<AuthProvider>` for the root composition, and additionally registers each by name so a consumer can resolve `firebase-google` alone — which is what the exchange flow does when it needs the `CredentialStreamProvider` view. Sharing the gateway is not an optimization; it is what makes the credential stream coherent, since all three instances observe the same underlying credential-change source.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L272)

When no gateway is passed, the registration falls back to `_UnwiredFirebaseGateway`, the family's uniform unwired default: every `call` throws and every `events` stream errors with a non-recoverable `channel_not_wired`, mirroring the sibling platform adapters. The consequence for an app is pleasant — a partially wired composition root compiles and runs, and fails typed at first use with a message naming the fix, rather than throwing a null-dereference at startup.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289)

Once registered, the provider inherits the whole `AuthService` lifecycle without any Firebase-specific handling. A sign-in persists an `AuthSession` through the `SessionPort`; a relaunch builds a fresh `AuthService` over the same store and `restore()` resolves the identical identity with **zero gateway calls**, because restore reads the store rather than re-prompting; and `currentSession()` refreshes a token expiring inside the refresh window by calling the provider's `refresh`, which is the forced-refresh path described above. The test suite asserts exactly this call sequence — `['signInWithGoogle', 'refreshToken']` — against a frozen clock.

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L332-L403), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L99)

## Testing the Provider Without a Firebase Project

Every behaviour above is verified against `FakeFirebaseGateway`, an in-memory implementation of the seam that records calls and listens, scripts canned responses and errors per method name, and exposes a broadcast controller for events. This is the payoff of the seam being an abstract interface with only two members: the entire dispatch, decode, refresh, sign-out, and stream contract is testable in milliseconds with no native runtime, no `Firebase.initializeApp()`, and no plugin binaries. The double's optional `replayCurrentFirst` flag is the only piece of protocol fidelity it models, and it exists solely to prove the provider does not double-deliver the current credential.

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L406-L468), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31)

| Test group | Requirement | What it pins |
| --- | --- | --- |
| method dispatch + payload mapping | FR-001, FR-002 | method name per enum, extras forwarding, `kind`, default and custom `id`, malformed payload |
| credential stream | FR-003, FR-004 | current-first single delivery, null-means-signed-out, typed stream errors |
| token lifecycle | FR-005, FR-006 | `forceRefresh: true`, `invalid_credentials` propagation, non-throwing `signOut` |
| restore + auto-refresh | FR-009 | relaunch without re-prompt, refresh inside the window |

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L7-L22), [spec.md](specs/007-firebase-auth-provider/spec.md#L29-L52)

## Where to Go Next

With the port-side behaviour settled, the natural next step is the seam it dispatches over: [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events) documents the two-method protocol in full, followed by [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization) for the only file in the family that imports `firebase_auth`, `google_sign_in`, and `sign_in_with_apple`. To see why the `credentialStream` capability exists at all, read [CredentialStreamProvider and the Storefront Token-Exchange Flow](22-credentialstreamprovider-and-the-storefront-token-exchange-flow); for the configuration files and console toggles a real project needs, continue to [Real-Project Firebase Setup and the Zero-Plugin-Import Guarantee](23-real-project-firebase-setup-and-the-zero-plugin-import-guarantee). Background on the port contract this class implements is in [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures), and the registration mechanics it relies on are in [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract).