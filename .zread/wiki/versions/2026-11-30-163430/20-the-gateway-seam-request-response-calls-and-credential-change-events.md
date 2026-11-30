Every interaction between the Firebase adapter and the outside world funnels through a single abstract interface, `FirebaseAuthGateway`. It is deliberately minimal — **two methods, two verbs**: a request/response `call` that performs sign-in, refresh, and sign-out, and an `events` stream that reports credential changes. This page documents that seam as a *contract*: the wire shapes it guarantees, the null and error semantics it encodes, and the two-layer realization (a raw plugin-wired gateway and a channel decorator) that both satisfy the same interface. The concrete plugin plumbing that stands behind the seam — nonce generation and protocol-code normalization — is the subject of [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization), while the provider that sits *on top* of the seam is covered in [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch).

## The Seam as a Two-Surface Contract

The seam is declared as an `abstract class` in the core package, and its two methods are the provider's *only* view of the Firebase runtime (spec 007, FR-007). The request/response surface is `Future<Map<String, Object?>?> call(String method, Map<String, Object?> args)`, and the credential-change surface is `Stream<Object?> events(String method, Map<String, Object?> args)`. Both take a method name and an argument map, so the seam is a single multiplexed channel rather than a fat interface of named operations — the method string selects the operation, and the map carries its parameters. This shape is what makes the seam **fully implementable in memory**: a test double can script `call` return values and `events` emissions, so every provider behavior is verifiable without a live Firebase project.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31), [spec.md](specs/007-firebase-auth-provider/spec.md#L95-L101)

The two surfaces are not symmetric in cardinality, and that asymmetry is the whole point of the design. `call` is a **single-shot** request/response: it completes once with a payload map, `null`, or a typed failure. `events` is a **long-lived** stream: it emits the current credential first and then every subsequent change, with `null` marking a signed-out state. The provider consumes `call` for discrete actions (`signIn`, `refresh`, `signOut`) and consumes `events` once, lazily, to back its `CredentialStreamProvider` capability. The seam therefore models exactly the two shapes a Firebase-backed identity source needs — imperative commands and an observable credential lifecycle — and nothing more.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L20-L31), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L136)

```mermaid
graph LR
    subgraph Core["zuraffa_auth (core port)"]
        Provider["FirebaseAuthProvider<br/>consumer · page 19"]
        Seam["FirebaseAuthGateway<br/>abstract seam · THIS PAGE"]
    end
    subgraph Federated["zuraffa_auth_firebase (plumbing)"]
        Plugins["FirebasePluginsGateway<br/>raw plugin seam · page 21"]
        Channel["FirebaseAuthChannel<br/>envelope + taxonomy"]
        Unwired["_UnwiredFirebaseGateway<br/>fail-typed default"]
    end
    Provider -->|holds only| Seam
    Plugins -.->|implements| Seam
    Channel -.->|implements| Seam
    Unwired -.->|implements| Seam
    Plugins -->|channel getter| Channel
```

## The Request/Response Surface: `call`

The `call` surface multiplexes five operations over the method string, plus a fallthrough that returns an `unknown_method` error payload for anything unrecognized. The three sign-in methods map one-to-one to the `FirebaseSignInMethod` values the provider dispatches; `refreshToken` and `signOut` complete the lifecycle. The provider builds the argument map — for sign-in it forwards only the credential *extras* (nonces, scopes), because the actual identity is chosen by the plugin flow (the account picker or the anonymous server call), not by data crossing the seam.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L34-L57), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L57-L70)

| Method | Surface | Provider-supplied args | Success payload | Notes |
| --- | --- | --- | --- | --- |
| `signInAnonymously` | `call` | credential extras | credential map | no user interaction |
| `signInWithGoogle` | `call` | credential extras | credential map | account picker behind the seam |
| `signInWithApple` | `call` | credential extras (nonce) | credential map | nonce + scopes travel as extras |
| `refreshToken` | `call` | token fields + `forceRefresh` | credential map | forced token refresh |
| `signOut` | `call` | `{accessToken}` | `{'signedOut': true}` | best-effort; provider swallows failures |
| `credentialChanges` | `events` | `{}` | stream of credential / `null` | first emission is the current credential |

A successful `call` returns a **credential map** whose keys are a fixed, documented set. The `uid` and `idToken` are always present on success and become the provider's `subject` and `accessToken` respectively; `email`, `displayName`, and `expiresAt` are included only when non-null. Notably, the raw plugin gateway never emits `tokenType` or `scope` — the provider defaults `tokenType` to `'Bearer'` and leaves `scope` null, so those keys are read defensively rather than guaranteed by the seam.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L139-L153), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L71-L83)

| Key | Type | Presence on success | Consumed as |
| --- | --- | --- | --- |
| `uid` | `String` | always | `AuthResult.subject` |
| `idToken` | `String` | always | `AuthToken.accessToken` |
| `email` | `String?` | only if non-null | `AuthResult.email` |
| `displayName` | `String?` | only if non-null | `AuthResult.displayName` |
| `expiresAt` | `int?` (ms since epoch) | only if non-null | `AuthToken.expiresAt` |
| `tokenType` | `String?` | not emitted by plugin gateway | defaults to `'Bearer'` |
| `scope` | `String?` | not emitted by plugin gateway | defaults to `null` |

The seam's error model is encoded **in-band, as data, not as thrown protocol failures**. A protocol failure is returned as an error envelope — `{'error': {'code', 'message'}}` — and a `null` return means "no payload" (a signed-out user on a sign-in, or an empty response). The raw gateway is careful never to throw a *protocol* failure; it normalizes every plugin error into that envelope. The channel is the layer that reads the envelope and re-surfaces it as a typed exception, which is why the seam's contract and the channel's typing are two halves of one design.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L16-L20), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L155-L157)

| Outcome | Wire shape at the seam | Surfaced by the channel as |
| --- | --- | --- |
| success | credential map | the returned map |
| protocol failure | `{'error': {'code', 'message'}}` | typed `FirebaseAuthException` (or `AuthException` for `no_credentials`) |
| signed-out / no user | `null` (call return) | `null` |
| transport failure | thrown from the underlying invoke | `channel_error` (non-recoverable) |
| timeout | envelope timeout sentinel | recoverable `timeout` |

## The Credential-Change Surface: `events`

The `events` surface is the seam's observable half. The provider calls it with the method `credentialChanges`, and the underlying plugin gateway binds that to firebase_auth's `idTokenChanges`, which **fires the current user immediately on listen**. That listen-time emission is what gives the seam its replay guarantee: the first event is always the *current* credential, and every event after it is a subsequent change. A consumer that re-subscribes — for example the storefront token exchange returning from offline mode — receives the current credential exactly once, with no manual replay layered on top.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L59-L68)

```mermaid
sequenceDiagram
    participant P as FirebaseAuthProvider
    participant G as Gateway events seam
    participant FB as firebase_auth.idTokenChanges
    P->>G: events('credentialChanges', {})
    G->>FB: listen
    FB-->>G: current user (fires on listen)
    G-->>P: {uid, idToken, ...}  (first emission)
    Note over P: re-subscribe after offline → current credential exactly once
    FB-->>G: later change
    G-->>P: {uid, idToken, ...} or null
```

The event payload uses the *same* credential-map shape as `call`, and `null` is the signed-out signal — a `null` event, or a payload whose `uid` or `idToken` is missing, is interpreted as signed-out by the consumer. Errors on this surface are also delivered as stream errors rather than thrown synchronously: an error envelope in the stream becomes a typed `FirebaseAuthException` on the stream's `onError`, and a raw thrown error is wrapped as a non-recoverable `channel_error`. This keeps the event surface uniform with the request/response surface — data in, typed failures out, `null` for absence.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L41-L81)

## Two Layers, One Interface: Raw Seam and Channel Decorator

The seam's most elegant property is that **both** concrete implementations satisfy the *same* `FirebaseAuthGateway` interface, so the provider is agnostic to which one it holds. `FirebasePluginsGateway` is the raw, plugin-wired implementation — it imports `firebase_auth`, `google_sign_in`, and `sign_in_with_apple` and returns in-band error payloads. `FirebaseAuthChannel` is a *decorator* that also `implements FirebaseAuthGateway`, but wraps a raw `invoke`/`listen` pair with the shared `PlatformAuthEnvelope` and the Firebase taxonomy, converting in-band error payloads into typed throws. The provider cannot tell the difference; it just calls `call` and `events`.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L21-L32), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L39)

The bridge between the two layers is the `FirebasePluginsGateway.channel` getter, which returns a `FirebaseAuthChannel` wired to the gateway's *own* `call` and `events` (`invoke: call, listen: events`). This is the recommended registration argument: passing `FirebasePluginsGateway().channel` gives the provider a seam whose protocol failures arrive already typed, rather than as raw maps the provider would have to interpret. The envelope's decode, timeout, and typed-error plumbing that make this work are the shared machinery documented in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing); the seam simply supplies the `invoke` and `listen` functions that machinery drives.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L29-L32), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L30-L39), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L6-L18)

```mermaid
graph TD
    subgraph Registration["Recommended wiring"]
        Raw["FirebasePluginsGateway<br/>(raw call / events)"]
        Getter[".channel getter"]
        Decorated["FirebaseAuthChannel<br/>(invoke: call, listen: events)"]
        Raw --> Getter --> Decorated
    end
    Decorated -->|typed FirebaseAuthException| Provider["FirebaseAuthProvider"]
    Raw -.->|in-band error payload| Provider
    classDef raw fill:#fde,stroke:#c39
    classDef typed fill:#def,stroke:#39c
    class Raw raw
    class Decorated,Provider typed
```

## The Unwired Default: Fail-Typed Until Injected

Because the seam is an interface, the composition root can register the three method instances *before* a real gateway exists. When no gateway is passed to `registerFirebaseAuthDependencies`, the root substitutes an `_UnwiredFirebaseGateway` whose `call` throws and whose `events` errors with a single typed `channel_not_wired` failure on first use. This mirrors the sibling adapters' unwired behavior and guarantees that a misconfigured app fails loudly and typed — never with a raw plugin exception or a silent no-op — while still allowing the rest of the composition to be assembled.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L54), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289)

The seam's behavioral contract is pinned by scripted in-memory doubles in the test suite: a `_ScriptedInvoke` returns programmed response maps (or throws/hangs to exercise the transport and timeout paths), and a `_ScriptedListen` emits programmed events and errors. These doubles implement the seam directly, which is the concrete proof of FR-007's claim that the seam is fully testable without a live Firebase project — and the reason the seam, not the plugin, is the true unit boundary of the adapter.

Sources: [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L26-L89), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L295-L324)

## Reading Next

With the seam contract established, the natural next step is to see the concrete implementation that stands behind it — how the raw gateway generates the Apple nonce and normalizes dashed plugin codes into the taxonomy in [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization). To see the *consumer* of the credential-change surface — the storefront token exchange that subscribes to `credentialStream` — continue to [CredentialStreamProvider and the Storefront Token-Exchange Flow](22-credentialstreamprovider-and-the-storefront-token-exchange-flow). For the provider that dispatches across this seam, return to [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch).