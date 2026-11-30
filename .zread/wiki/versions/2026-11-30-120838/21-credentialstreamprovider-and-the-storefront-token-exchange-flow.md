`CredentialStreamProvider` is the only place where spec 007 **extends** the `AuthProvider` port instead of implementing it, and it exists for exactly one consumer shape: a storefront backend that does not accept a Firebase identity token as its own session credential. The capability exposes a single getter — `credentialStream`, a stream of `AuthResult?` — and the contract around that stream is the entire integration surface a vendure-style exchange depends on: the current credential on subscription, every subsequent change as it happens, `null` for signed-out, and no Firebase type ever crossing the boundary. This page documents that capability from the consumer's side: what the four contract clauses mean operationally, how the snapshot is constructed, why there is deliberately no replay layer, how errors behave on a stream that must stay alive, and how the exchange coexists with `AuthService` rather than replacing it.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86), [spec.md](specs/007-firebase-auth-provider/spec.md#L11-L21), [spec.md](specs/007-firebase-auth-provider/spec.md#L70-L84)

## The Capability Split: Why the Exchange Lives Off the Port

The base `AuthProvider` port is a **pull** interface: `signIn`, `refresh`, and `signOut` are futures the caller awaits, and they cover the app's own session lifecycle. A storefront token exchange has the opposite shape — it is a **push** consumer that must learn about credential changes it did not initiate, including a token refresh performed by a different part of the app and a sign-out that happened while it was offline. Modelling that as a fourth method on `AuthProvider` would force every adapter in the family — password servers, Android Credential Manager, Apple authorization, macOS local authorization — to implement a stream that has no meaning for them. The capability is therefore a separate abstract class, and consumers probe for it with a type test before subscribing, which is the documented usage pattern in the port's own doc comment.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L86), [README.md](packages/zuraffa_auth_firebase/README.md#L30-L39)

```mermaid
flowchart LR
    subgraph PORT["zuraffa_auth (app-facing, pure Dart)"]
        AP["AuthProvider<br/>signIn · refresh · signOut<br/>(pull, awaited)"]
        CSP["CredentialStreamProvider<br/>credentialStream<br/>(push, subscribed)"]
    end
    FAP["FirebaseAuthProvider<br/>implements BOTH"]
    OTH["Android · iOS · macOS adapters<br/>AuthProvider only"]
    EX["storefront token exchange<br/>(consumer)"]
    AS["AuthService<br/>restore · auto-refresh · persist"]

    AP --- FAP
    CSP --- FAP
    AP --- OTH
    AS -->|awaits| AP
    EX -->|type test, then listens| CSP
    FAP -->|one gateway, three method instances| GW["FirebaseAuthGateway"]
```

The practical consequence of the split is that the exchange is **not** wired through `AuthService`. `AuthService` composes `List<AuthProvider>` and owns sign-in, restore, the lazy refresh window, and persistence; nothing in the service layer references `credentialStream`. The two consumers read the same underlying credential through two different channels — the service pulls a token bundle at sign-in and refresh time, the exchange subscribes to a push feed — and the composition root registers the providers so both can reach them.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L10-L48), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L78-L86)

## The Four Clauses of the Exchange Contract

Everything a storefront exchange needs to know is contained in four clauses, each of which maps to a specific implementation mechanism and a specific test. The clauses are not aspirational documentation — they are pinned by the suite, and the table below is the audit trail from contract to code to verification.

| Clause | Consumer meaning | Implementation mechanism | Pinned by |
| --- | --- | --- | --- |
| Current credential on subscription | The exchange never waits cold and never needs a separate "who am I" call | Gateway protocol's first emission (`idTokenChanges` fires the current user on listen); the provider adds **no** replay of its own | `replayCurrentFirst` test asserting a one-element second subscription |
| Every subsequent change as it happens | Sign-in, forced token refresh, and sign-out all reach the exchange without polling | `Stream.multi` wrapping `gateway.events('credentialChanges', const {})` | `credentialChanges` listen + snapshot mapping test |
| `null` element is signed-out | One branch clears the storefront session | `_snapshotFrom` returns `null` for a `null` event **and** for a map missing `uid` or `idToken` | `a payload with a null uid or null idToken is signed-out` |
| Identity token = `token.accessToken`, subject = uid | The backend receives a short-lived JWT it verifies itself, plus the provider user id | `AuthResult` construction inside `_snapshotFrom`; `AuthToken.accessToken` carries `idToken` | snapshot assertions on `subject` and `token.accessToken` |

Sources: [spec.md](specs/007-firebase-auth-provider/spec.md#L70-L84), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L140-L222), [auth_token.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.dart#L11-L17)

The payload the exchange actually receives is the canonical Firebase payload, decoded into port types: `uid` becomes `AuthResult.subject`, `idToken` becomes `AuthToken.accessToken` with `tokenType` defaulting to `Bearer`, and `email`/`displayName`/`expiresAt` are carried through when present. The plugin-wired gateway is what produces that map, and it does so identically for the request/response surface and the event surface — `_payloadFrom` is shared — so a credential obtained from the stream is byte-for-byte the same shape as one obtained from `signIn`.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L59-L68), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L139-L153), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181)

## The Storefront Exchange, End to End

The sequence below is the flow the contract is designed to support. Read it as the consumer's-eye view: the app signs in through the port (persistence handled by `AuthService`), the exchange independently subscribes to the provider it cares about, and from that point on the storefront session is a **derived** artifact — re-derived on every credential emission and destroyed on the `null` one.

```mermaid
sequenceDiagram
    participant App
    participant P as FirebaseAuthProvider
    participant GW as FirebaseAuthGateway
    participant EX as Storefront exchange
    participant SF as Storefront backend

    App->>P: signIn(AuthCredentials)
    P->>GW: call('signInWithGoogle', extras)
    GW-->>P: {uid, idToken, expiresAt?}
    P-->>App: AuthResult (persisted by AuthService)

    EX->>P: credentialStream.listen(exchange)
    P->>GW: events('credentialChanges', {})
    GW-->>EX: current credential (first emission)
    EX->>SF: identity token = accessToken, subject = uid
    SF-->>EX: storefront session

    Note over GW,EX: later, from anywhere in the app
    GW-->>EX: refreshed credential
    EX->>SF: re-exchange → new storefront session
    GW-->>EX: null
    EX->>SF: clear storefront session
```

Two properties of this sequence are load-bearing. First, the exchange's subscription is **independent of the sign-in call** — it can be established before or after sign-in and still converges, because the current credential is replayed by the protocol on every fresh subscription. Second, the refresh case requires no cooperation from `AuthService`: the plugin-wired gateway force-refreshes on the provider's `refresh`, and `idTokenChanges` emits the new token, so both the app's session and the storefront session advance from the same event.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L63-L103), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L59-L68), [README.md](packages/zuraffa_auth_firebase/README.md#L42-L58), [spec.md](specs/007-firebase-auth-provider/spec.md#L37-L42)

## Snapshot Construction: The Consumer's Contract in Miniature

`_snapshotFrom` is four lines of branching that encode the entire signed-out rule, and the table below is the exhaustive decision table a consumer can rely on. The important asymmetry is between **absent credential** and **malformed event**: a map that lacks `uid` or `idToken` is not an error, it is a sign-out, whereas a non-map, non-null element is a protocol violation and surfaces as a typed non-recoverable `malformed_response`. An exchange that treats both identically would either crash on protocol drift or, worse, silently clear a live storefront session on a decoding hiccup.

| Event arriving from the gateway | Emission on `credentialStream` |
| --- | --- |
| `null` | `null` — signed-out |
| Map with `String` `uid` **and** `String` `idToken` | `AuthResult` snapshot |
| Map missing either field, or either field non-string | `null` — signed-out |
| Non-map, non-null element | stream error `malformed_response` (non-recoverable) |
| Stream error from the gateway | forwarded untouched to `onError` |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L155-L181), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L176-L189), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L224-L246)

There is one subtlety in the plumbing that a consumer will notice the first time it writes an `onError` handler. `_snapshotFrom` is invoked inside a `try`, and its throw is routed to `controller.addError` rather than allowed to escape. That is not defensive decoration: a throw escaping a stream data handler becomes an unhandled zone error and terminates the stream, so the consumer's `onError` would never fire and the exchange would go permanently deaf. Routing through `addError` keeps the error typed, keeps the subscription alive, and keeps the failure visible at the consumer's own error handler.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L121-L134), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L224-L246)

## Exactly-Once Resubscribe: The Deliberate Absence of a Replay Layer

The most consequential decision in `credentialStream` is what it does **not** contain. There is no `behaviorSubject`, no cached last value, no manual replay buffer — the getter is a bare `Stream.multi` that subscribes to `gateway.events('credentialChanges', const {})` and forwards. This is correct only because the gateway protocol makes current-first a requirement, and the plugin-wired gateway satisfies it structurally by wrapping firebase_auth's `idTokenChanges`, which fires the current user immediately on listen. Adding a replay layer on top would deliver the current credential **twice** to every re-subscribing exchange — and the offline-return path is exactly where that duplicate would land, causing a redundant storefront exchange or, if the first exchange invalidated the second's token, a spurious sign-out.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L121), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L27-L30), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_plugins_gateway.dart#L59-L68), [README.md](packages/zuraffa_auth_firebase/README.md#L44-L54)

The test suite pins this with a switch rather than a comment: `FakeFirebaseGateway.replayCurrentFirst` makes the double honor the protocol's current-first emission, and the test asserts that a second subscription receives exactly one element. Off by default, the same double scripts a bare live stream, which is what the simpler mapping tests need.

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L191-L222), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L424-L467)

## Error Semantics: An Error Is Not a Sign-Out

The stream is typed at two layers, and the consumer sees only the result. Below the provider, `FirebaseAuthChannel.events` applies a `StreamTransformer` that converts an in-band `{'error': {...}}` payload into a stream error, wraps a raw thrown error as non-recoverable `channel_error`, passes already-typed `FirebaseAuthException`/`AuthException` through untouched, and maps `no_credentials` to the port's `invalid_credentials`. Above that, the provider forwards whatever arrives via `onError: controller.addError` without inspecting it. The net effect is that every failure on `credentialStream` is a typed exception with a stable `code` and a `recoverable` flag, never a raw plugin type.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L41-L95), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L134-L134), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L146-L195)

| Failure on the stream | Code | Recoverable | Correct consumer reaction |
| --- | --- | --- | --- |
| Network/rate-limit/cancellation during a token read | `network_request_failed`, `too_many_requests`, `user_cancelled` | yes | Keep the subscription and the current storefront session; retry later |
| No current user during a refresh read | `invalid_credentials` (mapped from `no_credentials`) | typed port error | Treat as a credential problem, not as a sign-out event |
| Non-map event on either layer | `malformed_response` | no | Report; do not clear the session |
| Raw transport/plugin failure | `channel_error` | no | Report; the subscription survives |
| Gateway not injected at registration | `channel_not_wired` | no | Fix the composition root |

The rule that follows is the one an exchange must internalize: **only a `null` element clears the storefront session.** An error means "this read failed", not "the user signed out", and because `addError` does not close the controller, the next emission still arrives on the same subscription. The unwired default is the cleanest illustration — `_UnwiredFirebaseGateway.events` returns `Stream<Object?>.error(_error)`, so a consumer that registers before `Firebase.initializeApp()` gets a typed `channel_not_wired` on the stream rather than a hang.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase/firebase_auth_channel.dart#L14-L18), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L35-L54), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L274-L289), [spec.md](specs/007-firebase-auth-provider/spec.md#L102-L111)

## Construction, Lifecycle, and the Three-Instance Question

`credentialStream` is a getter that builds a fresh single-subscription `Stream.multi` on **every access**, and `controller.onCancel` cancels the upstream subscription. The port documents the stream as broadcast, and the semantics are broadcast — current credential per listener, no shared cursor — but the construction is per-subscription, which has a concrete consequence for consumer code: each listener must call `provider.credentialStream.listen(...)` (as every test and the README example do) rather than storing one stream object and attaching two listeners to it. Cancellation propagates cleanly, so a disposed exchange stops the underlying plugin stream instead of leaking it.

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L114-L136), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L78-L85), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L202-L209)

The composition root registers **three** `FirebaseAuthProvider` instances — `firebase-anonymous`, `firebase-google`, `firebase-apple` — all sharing one gateway, and all three satisfy `CredentialStreamProvider`. That is intentional: the exchange consumes the stream "from any instance", because every instance listens to the same gateway event with the same empty argument map. The exchange should subscribe to the instance the app actually signs in with, and must not subscribe to all three, since each subscription is an independent current-first delivery of the same credential.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L20-L32), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L263-L271), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L41-L48)

```dart
// after Firebase.initializeApp():
registerFirebaseAuthDependencies(
  getIt,
  gateway: FirebasePluginsGateway().channel,
);
registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>());

final auth = getIt<AuthService>();
await auth.signIn(
  'firebase-google',
  const AuthCredentials(identifier: '', secret: ''),
);

// the exchange: one subscription, current credential first
final provider =
    getIt<FirebaseAuthProvider>(instanceName: 'firebase-google');
if (provider is CredentialStreamProvider) {
  provider.credentialStream.listen(
    (credential) {
      if (credential == null) return; // signed out — clear the session
      // credential.token.accessToken — the short-lived identity token
      // credential.subject — the Firebase uid
      // → exchange for the storefront session
    },
    onError: (Object e) {
      // typed failure; the subscription stays alive
    },
  );
}
```

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L15-L58), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L4-L33), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L16-L27)

## Verification Map

The credential-stream contract is verified entirely in pure Dart against an in-memory double, with no Firebase project involved — which is the payoff of the seam being an abstract interface with an `events` surface.

| Guarantee | Test |
| --- | --- |
| The capability is actually implemented | `the provider is a CredentialStreamProvider (the port extension)` |
| Subscription hits `credentialChanges` and maps the snapshot | `listens on credentialChanges and maps the credential snapshot` |
| Missing `uid`/`idToken` is signed-out, not an error | `a payload with a null uid or null idToken is signed-out` |
| Re-subscribe yields the current credential exactly once | `a re-subscribing listener receives the current credential exactly once` |
| Malformed events reach `onError` typed, stream survives | `a malformed (non-map) event surfaces typed via onError, not as a zone error` |
| Gateway stream errors are not swallowed | `stream errors surface typed, not swallowed` |
| Channel types both payload and error events | `payload events decode; error payloads surface as stream errors` |
| Every registered instance carries the capability | composition test asserting `providers.every((p) => p is CredentialStreamProvider)` |

Sources: [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L140-L274), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L414-L467), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L146-L195), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L263-L271)

## Where to Go Next

The capability sits on the port, so the natural next read is [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures) for the base contract this one extends, and [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](18-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) for the pull-side methods that share the same gateway. For the transport that makes current-first structurally true, read [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events) and [Plugin-Wired Gateway: Nonce Generation and Protocol Code Normalization](20-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization). To see how the app's own session advances alongside the exchange, continue to [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out), and for real-project configuration and the zero-plugin-import guarantee, see [Firebase Real-Project Setup and Zero-Plugin-Import Guarantee](22-firebase-real-project-setup-and-zero-plugin-import-guarantee).