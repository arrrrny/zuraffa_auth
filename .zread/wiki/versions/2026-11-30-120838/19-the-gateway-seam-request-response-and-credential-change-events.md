The **gateway seam** is the single boundary through which the entire Firebase integration touches the outside world. It is an abstract port — `FirebaseAuthGateway` — with exactly two surfaces: a **request/response** method (`call`) for discrete operations like sign-in and refresh, and a **credential-change event** method (`events`) for the long-lived stream that a token exchange subscribes to. Everything above the seam (the `FirebaseAuthProvider` on the `AuthProvider` port) speaks only these two shapes; everything below it (the plugin-wired gateway and the envelope-and-taxonomy channel) is a swappable implementation detail. This page documents the seam itself: its contract, its wire protocol on both surfaces, and how the two directions are typed so that no raw plugin type ever leaks across the boundary.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L10-L33)

## The Two Surfaces of One Port
The seam is declared as a single abstract class with two methods, and the deliberate minimalism is the point: the port is small enough to be implemented entirely in memory, which is what makes every provider behavior testable without a live Firebase project. `call` is the **request/response** surface — one method name plus an argument map in, one nullable payload map out — and it covers the five discrete operations the provider dispatches (`signInAnonymously`, `signInWithGoogle`, `signInWithApple`, `refreshToken`, `signOut`). `events` is the **credential-change** surface — one method name (`credentialChanges`) plus an argument map in, one `Stream<Object?>` out — and it carries the current credential as its first emission followed by every subsequent change, with a `null` element meaning signed-out. The two surfaces are intentionally asymmetric: request/response is a single future, events is a stream, because their lifetimes are fundamentally different.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L20-L31), [spec.md](specs/007-firebase-auth-provider/spec.md#L95-L101)

The following diagram shows how the two seam surfaces sit between the app-facing provider and the plugin implementations, and how the channel wraps each surface with its own typing machinery. Read it top-to-bottom: the provider only ever sees the port; the port is implemented twice — once by the channel (which adds typing) and once by the plugins gateway (which adds the real plugins) — and the channel itself delegates the raw transport to injected `invoke`/`listen` seams.

```mermaid
flowchart TD
    P["FirebaseAuthProvider<br/>(AuthProvider port)"]
    subgraph SEAM["FirebaseAuthGateway (the seam)"]
        C["call(method, args)<br/>request/response"]
        E["events(method, args)<br/>credential-change stream"]
    end
    CH["FirebaseAuthChannel<br/>envelope + taxonomy"]
    PG["FirebasePluginsGateway<br/>the only plugin importer"]
    INV["invoke seam<br/>(injected)"]
    LIS["listen seam<br/>(injected)"]
    PLUG["firebase_auth · google_sign_in<br/>sign_in_with_apple"]

    P -->|signIn / refresh / signOut| C
    P -->|credentialStream| E
    C --> CH
    E --> CH
    CH --> INV
    CH --> LIS
    INV --> PG
    LIS --> PG
    PG --> PLUG
```

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L48), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L10-L45), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L12-L32)

## The Request/Response Wire Protocol
On the `call` surface, the seam speaks a **payload protocol** rather than typed return values: a successful operation returns a plain `Map<String, Object?>`, and a failure is signaled in-band as an error payload `{'error': {'code', 'message'}}` (or, for a thrown transport failure, is caught and re-expressed the same way). This keeps the seam language-neutral and fully scriptable — a test double simply returns canned maps. The plugin-wired gateway is the reference implementation of this protocol: it dispatches each method name to a plugin flow, decodes the successful plugin result into the canonical payload (`uid`, `idToken`, optional `email`/`displayName`/`expiresAt`), and wraps every thrown plugin error into the error-payload shape via `protocolCode`, so the gateway itself never throws a protocol failure. The table below summarizes the request/response contract as the seam defines it.

| `call` method | Args | Success payload | Failure |
| --- | --- | --- | --- |
| `signInAnonymously` | provider extras | `{uid, idToken, email?, displayName?, expiresAt?}` | error payload / typed |
| `signInWithGoogle` | provider extras | same payload | error payload / typed |
| `signInWithApple` | provider extras (nonce flows through) | same payload | error payload / typed |
| `refreshToken` | token fields + `forceRefresh: true` | `{uid, idToken, expiresAt?}` | error payload / typed |
| `signOut` | `accessToken` | any (best-effort) | swallowed by the provider |

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L20-L25), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L34-L57), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L139-L157), [README.md](packages/zuraffa_auth_firebase/README.md#L60-L71)

## The Credential-Change Event Wire Protocol
On the `events` surface, the seam carries a stream whose elements are either a **credential payload** (the same `{uid, idToken, …}` map shape as a successful `call`), a **`null`** element meaning signed-out, or a **typed error**. The current-credential-first guarantee is a protocol requirement, not an accident of the plugin: the plugin-wired gateway wraps firebase_auth's `idTokenChanges`, which fires the current user immediately on listen, so a fresh subscriber — for example the token exchange re-subscribing after offline mode — receives the current credential exactly once and never waits cold. The channel enforces the event typing with a `StreamTransformer`: a map carrying an `error` key becomes a stream error, a non-map non-null element becomes a non-recoverable `malformed_response`, an already-typed exception passes through untouched, and any other thrown error is wrapped as a non-recoverable `channel_error`. The result is that the event surface has the same all-typed guarantee as the request/response surface, but in stream form.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L27-L30), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L59-L68), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L41-L81), [README.md](packages/zuraffa_auth_firebase/README.md#L42-L58)

## How the Channel Types Both Surfaces
The channel is the seam's typing layer, and it wraps the two surfaces with two different pieces of shared machinery. For `call`, it delegates to `PlatformAuthEnvelope`, passing the injected `invoke` seam, the timeout, a factory that builds the adapter's own `FirebaseAuthException`, and a taxonomy hook that maps native codes to recoverable/non-recoverable; the envelope decodes the payload, converts error payloads and thrown transport failures into typed exceptions, and turns a call past the timeout window into a recoverable `timeout`. For `events`, it applies the `StreamTransformer` described above, reusing the same `_typed` factory and the same recoverable-code set so both surfaces agree on what a given code means. The recoverable set is deliberately tiny and lives as pure data on the channel — `user_cancelled`, `network_request_failed`, `too_many_requests` — with everything else (including provider-specific codes) preserved verbatim as non-recoverable.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L14-L39), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L44-L94), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L83-L101)

## How the Provider Consumes Both Surfaces
Above the seam, the `FirebaseAuthProvider` is a pure consumer of the two surfaces and never inspects a plugin type. Its `signIn`, `refresh`, and `signOut` each call `_invoke`, which wraps `gateway.call` and rejects a `null` payload as a non-recoverable `empty_response`; `signOut` additionally swallows every failure because best-effort revocation must never throw. Its `credentialStream` is built with `Stream.multi` around `gateway.events('credentialChanges', {})`, converting each event through `_snapshotFrom` — which maps `null` to a signed-out `null`, rejects a non-map event as `malformed_response`, and treats a payload missing `uid` or `idToken` as signed-out — and forwarding stream errors to the consumer's `onError`. This is the whole point of the seam: the provider's logic is written entirely against `call` and `events`, so it is exercised in tests against an in-memory double that scripts canned responses and a broadcast event source.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L112), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L414-L468)

## The Unwired Default: A Seam That Fails Safe
Because the seam is injectable, the composition root must handle the case where no gateway is supplied. It does so with `_UnwiredFirebaseGateway`, a null-object implementation whose `call` throws a non-recoverable `channel_not_wired` and whose `events` returns a stream that emits the same error. This mirrors the sibling adapters' unwired behavior and guarantees that a consumer who registers the Firebase dependencies before calling `Firebase.initializeApp()` — or simply forgets to pass a gateway — gets a typed, diagnosable failure on first use rather than a null-pointer crash deep inside a plugin. The seam is thus safe in every wiring state: fully plugin-backed, fully in-memory scripted, or unwired-but-typed.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L54), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289)

## Where to Go Next
The seam is the boundary; the pages that follow open up each side of it. To see how the plugin-wired gateway actually produces the seam's payloads — nonce generation for Apple and the normalization of dashed firebase and plugin cancellation codes into the taxonomy — continue to [Plugin-Wired Gateway: Nonce Generation and Protocol Code Normalization](20-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization). To see the consumer that subscribes to the `events` surface and turns the credential stream into a storefront token exchange, read [CredentialStreamProvider and the Storefront Token-Exchange Flow](21-credentialstreamprovider-and-the-storefront-token-exchange-flow). For the full method/error protocol table and the zero-plugin-import guarantee, see [Firebase Real-Project Setup and Zero-Plugin-Import Guarantee](22-firebase-real-project-setup-and-zero-plugin-import-guarantee). For the port that the seam sits beneath, return to [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures).