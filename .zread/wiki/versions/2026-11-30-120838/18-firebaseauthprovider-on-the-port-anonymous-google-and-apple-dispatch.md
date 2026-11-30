`FirebaseAuthProvider` is the family's fourth adapter, and the only one whose entire behavioral surface is **pure Dart**. It lives in the app-facing `zuraffa_auth` package, implements the existing `AuthProvider` port plus one deliberate port extension (`CredentialStreamProvider`), and knows Firebase only through an injected `FirebaseAuthGateway` seam — two abstract methods, `call` for request/response and `events` for the credential-change stream. Everything platform-specific (`firebase_auth`, `google_sign_in`, `sign_in_with_apple`) is pushed down into the federated `zuraffa_auth_firebase` package, so this class never imports a plugin and every dispatch decision, payload mapping, and failure classification is testable against an in-memory double. This page covers the provider itself: the method dispatch axis, the payload-to-`AuthResult` mapping, the refresh/sign-out lifecycle, the credential stream, and the typed failure surface. The seam's internals belong to [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events), and the plugin wiring to [Plugin-Wired Gateway: Nonce Generation and Protocol Code Normalization](20-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization).

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L10-L31), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31), [spec.md](specs/007-firebase-auth-provider/spec.md#L13-L27)

## Where the Provider Sits: Port Logic above the Seam

The architectural rule is a one-way dependency: the provider depends on the port and on an abstract seam, never on a plugin. That is what makes the dispatch table a `Map<FirebaseSignInMethod, String>` rather than a `switch` over plugin calls, and what lets the same class serve a live Firebase project and a scripted unit test without a conditional in the body.

```mermaid
graph TD
    subgraph Core["packages/zuraffa_auth (pure Dart)"]
        P["AuthProvider port<br/>signIn / refresh / signOut"]
        CSP["CredentialStreamProvider<br/>credentialStream"]
        FAP["FirebaseAuthProvider<br/>dispatch + mapping"]
        SEAM["FirebaseAuthGateway (abstract)<br/>call / events"]
        FAP -->|implements| P
        FAP -->|implements| CSP
        FAP -->|only view of Firebase| SEAM
    end
    subgraph Fed["packages/zuraffa_auth_firebase (Flutter)"]
        CH["FirebaseAuthChannel<br/>envelope + taxonomy"]
        PG["FirebasePluginsGateway<br/>plugin-wired"]
        REG["registerFirebaseAuthDependencies"]
    end
    CH -->|implements| SEAM
    PG --> CH
    REG -->|constructs 3 providers| FAP
    APP["Consuming app"] -->|zero plugin imports| REG
```

Read the diagram as a boundary contract: the arrows crossing from the federated package into the core all land on the abstract seam, and the only arrow leaving the core toward Firebase is the provider's dependency on that seam. The barrel export makes the boundary explicit — `zuraffa_auth.dart` exports the provider, gateway, exception, and `CredentialStreamProvider` from the core, while the federated barrel re-exports those same names plus its channel, plugin gateway, and composition root, so an app importing only `zuraffa_auth_firebase` still never sees a plugin type.

Sources: [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L18-L24), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L48)

## The Dispatch Axis: One Instance, One Method

A `FirebaseAuthProvider` instance signs in with exactly one method, selected at construction by `FirebaseSignInMethod` — `anonymous`, `google`, or `apple`. The constructor defaults to `anonymous` and derives the instance id as `firebase-<method>`, which is the mechanism that lets all three coexist inside a single `AuthService` (whose constructor indexes providers by `id`). Passing an explicit `id` overrides the default without touching the dispatch behavior. The `kind` getter is a pure function of the method: `anonymous` maps to `AuthProviderKind.anonymous`, while `google` and `apple` both map to `AuthProviderKind.oauth`, because from the port's perspective both are OAuth-style identity providers whose account picker lives behind the gateway.

| Constructor input | Gateway method invoked | `id` default | `kind` |
| --- | --- | --- | --- |
| `FirebaseSignInMethod.anonymous` | `signInAnonymously` | `firebase-anonymous` | `AuthProviderKind.anonymous` |
| `FirebaseSignInMethod.google` | `signInWithGoogle` | `firebase-google` | `AuthProviderKind.oauth` |
| `FirebaseSignInMethod.apple` | `signInWithApple` | `firebase-apple` | `AuthProviderKind.oauth` |

The dispatch table itself is a `static const` map from enum to protocol method name, so the three-way branch is data rather than control flow and the provider's `signIn` body stays method-agnostic. This is also why the class documentation shows the three-instance registration inline: the intended usage is one gateway shared by three providers, not one provider switching methods per call.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L14-L61), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L3-L13), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L4-L4), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L44-L65)

## signIn: Extras-Only Arguments, Strict Payload Mapping

`signIn` deliberately discards `AuthCredentials.identifier` and `AuthCredentials.secret` and forwards **only** `credentials.extras`. The reasoning is documented in the body: the sign-in identity is chosen by the plugin flow (the Google/Apple account picker, or anonymous server-side), so the only things that legitimately travel are provider-specific extras such as the Apple `nonce` or Google scopes. An app therefore calls `signIn('firebase-google', const AuthCredentials(identifier: '', secret: ''))` — the empty strings are placeholders, not inputs.

The returned payload map is then mapped field-by-field into the port's `AuthResult`, with one important asymmetry: `uid` becomes `subject` and `idToken` becomes the token's `accessToken`. That asymmetry is the whole point of the adapter — for exchange flows the short-lived identity token *is* the result token's access token, the JWT a storefront backend verifies. Both `uid` and `idToken` go through `_string`, which throws a non-recoverable `FirebaseAuthException('malformed_response')` when the key is missing, non-string, or empty; the remaining fields (`tokenType`, `expiresAt`, `scope`, `displayName`, `email`) are optional and pass through with a `'Bearer'` default for `tokenType`.

| Payload key | Required | Maps to | Absent behavior |
| --- | --- | --- | --- |
| `uid` | yes | `AuthResult.subject` | typed `malformed_response` |
| `idToken` | yes | `AuthToken.accessToken` | typed `malformed_response` |
| `tokenType` | no | `AuthToken.tokenType` | defaults to `'Bearer'` |
| `expiresAt` | no | `AuthToken.expiresAt` | `null` |
| `scope` | no | `AuthToken.scope` | `null` |
| `displayName` / `email` | no | `AuthResult.displayName` / `.email` | `null` |

Two failure paths reach the caller untouched. First, a `null` payload from the gateway is converted by the private `_invoke` helper into a non-recoverable `empty_response` exception, so "the channel returned nothing" is typed rather than a null-dereference. Second, any typed exception the gateway throws — `user_cancelled`, `network_request_failed`, or a provider-specific code — propagates through `signIn` unchanged, which is exactly what the acceptance scenario demands: never a raw plugin exception, always a `FirebaseAuthException` with its `recoverable` flag intact.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L84), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L140-L193), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L4-L42), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L22-L137)

## Token Lifecycle: Forced Refresh and Best-Effort Sign-Out

`refresh` is where the provider's contract with `AuthService`'s lazy refresh window becomes concrete. It calls the gateway's `refreshToken` with the *current* token's fields (`accessToken`, `refreshToken`, `tokenType`, `expiresAt`, `scope`) plus `'forceRefresh': true`, and maps the response back into a fresh `AuthToken` — again reading the new identity token from `idToken`. A signed-out refresh is not special-cased in the provider: the gateway surfaces the typed `AuthException.invalidCredentials`, which the provider lets through, satisfying the shared envelope rule that a rejected refresh is an `invalid_credentials` failure the service can act on.

`signOut` inverts the strictness. It invokes the gateway's `signOut` with the access token inside a bare `try`/`catch (_) {}` that swallows **every** failure, typed or transport. This is the port's own guarantee ("revokes best-effort; never throws") implemented literally, and it matters because `AuthService.signOut` chains it behind a `.catchError` as a second line of defense — the provider being unconditionally safe means sign-out can never block an app's local session teardown.

| Operation | Gateway method | Args | Result mapping | Failure policy |
| --- | --- | --- | --- | --- |
| `signIn` | `signInAnonymously` / `signInWithGoogle` / `signInWithApple` | `credentials.extras` only | `uid`→`subject`, `idToken`→`accessToken` | typed, propagates |
| `refresh` | `refreshToken` | token fields + `forceRefresh: true` | `idToken`→`accessToken` | typed, propagates (`invalid_credentials` when signed out) |
| `signOut` | `signOut` | `accessToken` | none | swallowed entirely |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L86-L112), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L53-L63), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L75-L77), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L276-L330)

## credentialStream: The Deliberate Port Extension

`CredentialStreamProvider` is the one place where spec 007 extends the port rather than implementing it. It is kept separate from `AuthProvider` on purpose — password servers and local-authorization adapters do not carry an exchange flow — and consumers probe for it with a type test before subscribing. The contract is a broadcast stream of `AuthResult?` where the current credential arrives on subscription, every subsequent change arrives as it happens, and a `null` element means signed-out.

The provider implements that contract as a thin `Stream.multi` wrapper over `gateway.events('credentialChanges', const {})`, and the most interesting decision in the file is what it *doesn't* do: it adds no manual replay on top of the gateway protocol. Because the plugin-wired gateway wraps firebase_auth's `idTokenChanges` — which fires the current user immediately on listen — the current credential is already the first emission. A re-subscribing consumer (the storefront exchange returning from offline mode) therefore receives the current credential exactly once, never cold and never duplicated; the test suite pins this with a `replayCurrentFirst` flag on the fake and asserts a single-element second subscription.

```mermaid
flowchart LR
    A["gateway.events('credentialChanges')"] --> B{"event shape"}
    B -->|null| C["emit null<br/>= signed out"]
    B -->|Map with uid and idToken| D["emit AuthResult<br/>subject=uid, accessToken=idToken"]
    B -->|Map missing uid or idToken| C
    B -->|non-map, non-null| E["addError typed<br/>malformed_response"]
    B -->|stream error| F["addError passthrough<br/>(typed)"]
    C --> G["consumer: exchange / clear"]
    D --> G
```

Snapshot construction lives in `_snapshotFrom`, and its rules are the consumer's contract in miniature: `null` is signed-out; a non-map, non-null event throws a non-recoverable `malformed_response`; a map whose `uid` or `idToken` is not a `String` is treated as signed-out (the "no uid or no identity token means signed-out" rule). The error plumbing has one subtlety worth naming: `_snapshotFrom` is called inside a `try` and its throw is routed to `controller.addError`, because a throw escaping a stream data handler would become an unhandled zone error and kill the stream instead of reaching the consumer's `onError`. Stream-level errors from the gateway are forwarded through `onError: controller.addError` untouched, and `onCancel` cancels the upstream subscription so a disposed listener stops the plugin stream.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L140-L274), [README.md](packages/zuraffa_auth_firebase/README.md#L42-L58)

## The Typed Failure Surface

Every failure the provider can produce is a `FirebaseAuthException` carrying `code`, `message`, and `recoverable` — a plain data class with no plugin types and no stack-trace semantics. The provider itself originates only three codes; the rest arrive from the channel and pass through. That split is what makes the taxonomy auditable: the app-facing package decides *shape* (strict payload, typed emptiness), the federated package decides *classification* (which native codes are recoverable).

| Code | Origin | Recoverable | Meaning |
| --- | --- | --- | --- |
| `malformed_response` | provider (`_string`, `_snapshotFrom`) | no | payload/event missing `uid` or `idToken`, or a non-map event |
| `empty_response` | provider (`_invoke`) | no | the gateway returned `null` for a request/response call |
| `user_cancelled`, `network_request_failed`, `too_many_requests`, `timeout` | channel taxonomy | yes | expected, retryable |
| `invalid_credentials` | channel (`no_credentials`) / gateway | — | port-level `AuthException`, signed-out refresh |
| `channel_error`, `channel_not_wired` | channel / unwired default | no | transport failure, or no gateway injected |
| provider-specific codes | channel | no | preserved verbatim |

The `channel_not_wired` case is the family's uniform unwired default: `registerFirebaseAuthDependencies` with no `gateway` argument substitutes a private gateway whose every call throws that typed error and whose `events` returns an error stream, mirroring the sibling adapters so a forgotten injection fails typed on first use rather than at registration.

Sources: [firebase_auth_exception.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_exception.dart#L1-L27), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L140-L193), [firebase_auth_channel.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_channel.dart#L10-L18), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54)

## Composition: Three Instances over One Gateway

The composition root builds the three method instances eagerly in a list, sharing one gateway, and registers that list as a `List<AuthProvider>` lazy singleton for the root `registerAuthDependencies` — plus each instance individually by name so the exchange flow can resolve `firebase-google` directly. Because the list is built once and the named singletons return the *same* objects, `getIt<FirebaseAuthProvider>(instanceName: 'firebase-google')` is identity-equal to the second element of the list, and every instance satisfies `is CredentialStreamProvider`, which is what lets a consumer subscribe to the stream from whichever method instance it holds.

| Registration | Type key | Value |
| --- | --- | --- |
| list | `List<AuthProvider>` | `[firebase-anonymous, firebase-google, firebase-apple]` |
| named | `FirebaseAuthProvider` by `provider.id` | the same three instances |
| injected | `FirebaseAuthGateway?` | shared by all three; unwired default when omitted |

Restore and auto-refresh need no Firebase-specific code: `AuthService` indexes providers by id, resolves the identity from the store on `restore()`, and calls `provider.refresh` when `currentSession` sees a token expiring inside its 60-second window — the provider's `refreshToken` dispatch is the only Firebase-aware step in that journey.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L247-L290), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L86-L147), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L332-L403)

## Verification Map

The provider's behavior is pinned by a single pure-Dart suite running against `FakeFirebaseGateway` — a scripted double with per-method `responses`/`errors`, a recorded `calls` list, a broadcast event source with `emit`/`emitError`, and the optional `replayCurrentFirst` mode that models the real gateway's current-first emission.

| Spec requirement | Test group | What is asserted |
| --- | --- | --- |
| FR-001 / FR-002 | method dispatch + payload mapping | correct gateway method per enum, `subject`/`accessToken` mapping, kinds and default ids, extras forwarding, `malformed_response`, typed propagation |
| FR-003 / FR-004 | credential stream | `isA<CredentialStreamProvider>()`, `credentialChanges` listen, null = signed-out, missing `uid`/`idToken` = signed-out, exactly-once current credential, typed `onError` for malformed events and stream errors |
| FR-005 / FR-006 | token lifecycle | `refreshToken` args including `forceRefresh`, `invalid_credentials` on signed-out refresh, `signOut` never throwing |
| FR-009 | restore + auto-refresh journey | relaunch restores the same identity with no second sign-in call; a token inside the window refreshes to a new access token |

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L1-L20), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L406-L468), [spec.md](specs/007-firebase-auth-provider/spec.md#L54-L118)

## Where to Go Next

The provider is only half the story: the seam it dispatches through is specified next in [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events), and the concrete plugin-backed implementation — nonce generation and protocol code normalization — in [Plugin-Wired Gateway: Nonce Generation and Protocol Code Normalization](20-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization). For the exchange flow that consumes `credentialStream`, continue to [CredentialStreamProvider and the Storefront Token-Exchange Flow](21-credentialstreamprovider-and-the-storefront-token-exchange-flow); for wiring a real project (and the zero-plugin-import guarantee), see [Firebase Real-Project Setup and Zero-Plugin-Import Guarantee](22-firebase-real-project-setup-and-zero-plugin-import-guarantee). To understand how the three instances are consumed by the service layer, read [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out) and [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract); for the port contract itself, start at [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures).