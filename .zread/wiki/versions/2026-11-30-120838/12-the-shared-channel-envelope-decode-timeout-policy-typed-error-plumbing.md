Every platform adapter in the zuraffa_auth family — Android, iOS, macOS, and the Firebase gateway — speaks to native code the same way: it invokes a method over a channel and awaits a reply. Before the `zuraffa_auth_platform` package existed, that reply-handling logic (decode the payload, guard against malformed responses, wrap transport failures, enforce a timeout, and translate native error codes into typed exceptions) was duplicated almost verbatim across three adapters. This page documents the **shared channel envelope** that now owns all of that machinery once, so that an adapter becomes nothing more than a constructor plus a recoverable-code data set. We examine the injected transport seams, the single `call` pipeline that every request flows through, the timeout policy, and the typed-error plumbing that always constructs the *calling* adapter's own exception type.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L108), [spec.md](specs/006-platform-core/spec.md#L15-L22)

## The Four Injected Seams
The envelope is deliberately ignorant of *how* a platform call is transported. Instead of importing `MethodChannel` or any plugin, it depends on four injected function typedefs, each a narrow contract the calling adapter satisfies. This is the seam that keeps the core package free of plugin imports and lets the same machinery serve a Method Channel, a Firebase gateway, or a test double interchangeably.

The first two seams describe the two directions of communication. `ChannelInvoke` is the **request/response** transport — it takes a method name and an argument map and returns a `FutureOr` payload. `ChannelListen` is the **event** transport introduced in spec 007 — a long-lived stream behind an adapter's exchange flow, where the current credential is the first emission, subsequent changes follow, and a `null` event means signed-out. The remaining two seams govern error construction: `PlatformExceptionFactory` builds the adapter's own typed exception (the core never invents a type of its own), and `PlatformErrorMapper` is the adapter's taxonomy hook that maps a native code to a typed failure — or returns `null` to fall through to the core default.

| Seam | Signature | Role |
| -- | -- | -- |
| `ChannelInvoke` | `(String method, Map args) → FutureOr<Object?>` | Injected request/response transport |
| `ChannelListen` | `(String method, Map args) → Stream<Object?>` | Injected credential-change event stream (spec 007) |
| `PlatformExceptionFactory` | `(String code, String message, {required bool recoverable}) → Exception` | Builds the *calling* adapter's typed exception |
| `PlatformErrorMapper` | `(String code, String message) → Exception?` | Adapter taxonomy hook; `null` falls through to core default |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L5-L30)

## The Anatomy of a Single `call`
Every platform request in the family funnels through one method: `PlatformAuthEnvelope.call(String method, Map<String, Object?> args) → Future<Map<String, Object?>?>`. The return type tells the story — a successful call yields the decoded payload map (or `null`), and *every* failure path throws a typed exception rather than leaking a raw error. The diagram below traces the decision tree the pipeline walks, from invoking the transport through to a decoded result or a typed throw.

```mermaid
flowchart TD
    A["call(method, args)"] --> B["Future.sync(invoke).timeout(window)"]
    B -->|"throws _EnvelopeTimeout"| T["onTyped('timeout', recoverable: true)"]
    B -->|"throws AuthException"| R["rethrow unmodified"]
    B -->|"throws anything else"| C["onTyped('channel_error', recoverable: false)"]
    B -->|"returns raw"| D{"raw == null?"}
    D -->|"yes"| N["return null"]
    D -->|"no"| E{"raw is Map?"}
    E -->|"no"| M["onTyped('malformed_response', recoverable: false)"]
    E -->|"yes"| F{"result['error'] is Map?"}
    F -->|"yes"| G["_typedError(method, error)"]
    F -->|"no"| H["return decoded result map"]
```

The key structural insight is the ordering of the `try` block's `on` clauses. The private sentinel `_EnvelopeTimeout` is caught *first* and converted into a recoverable `timeout`; an already-typed `AuthException` is caught *second* and rethrown untouched (so an upstream typed failure is never double-wrapped); and the bare `catch` last wraps everything else as a non-recoverable `channel_error` that embeds the method name and the underlying error text. Because `_EnvelopeTimeout` is a private class thrown only by the `onTimeout` callback, it can never be observed outside `call` — the timeout always surfaces as the adapter's own typed `timeout` failure.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L32-L94), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L110-L166)

## Decode and the Malformed-Response Guard
Once the transport returns, decoding is intentionally minimal and defensive. A `null` payload passes straight through as `null` — the envelope treats "no reply" as a legitimate outcome, not an error. Any non-null payload that is not a `Map` is rejected immediately as a non-recoverable `malformed_response`, quoting both the method and the offending payload. Only a genuine map is copied into a `Map<String, Object?>` and inspected for an `error` key. This guard is what allows the contract test to assert the envelope's blanket promise: for a throwing transport, a bare-integer reply, and an error-shaped map alike, `call` *never throws raw — it always throws typed*.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L80-L94), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L122-L184)

## Timeout Policy
The envelope owns exactly one timeout: its own **window** over the platform call, distinct from any native `timeout` error code an adapter might report. The window defaults to 30 seconds and is enforced with `Future.timeout`, whose `onTimeout` callback throws the private `_EnvelopeTimeout` sentinel. That sentinel is caught and translated into `onTyped('timeout', …, recoverable: true)` — a *recoverable* failure, because a slow call is something the caller can reasonably retry. The spec is explicit that the core owns only this envelope window; a native `timeout` code remains recoverable purely through each adapter's recoverable-code set, not through any logic in the core.

| Timeout concern | Owner | Recoverable |
| -- | -- | -- |
| Envelope's own call window (default 30s) | `PlatformAuthEnvelope` | Yes (`timeout`) |
| Native `timeout` error code | Adapter's `recoverableCodes` set | Yes (per adapter data) |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L50-L70), [spec.md](specs/006-platform-core/spec.md#L113-L117)

## Typed-Error Plumbing: Factory, Taxonomy, and the Common Mapping
The final concern is turning a native error payload into a typed exception, and this is where the envelope's "never invent a type" discipline is most visible. When the decoded map carries an `error` sub-map, `_typedError` extracts its `code` (defaulting to `'unknown'`) and `message` (defaulting to empty), then resolves the failure in a fixed three-step precedence.

First, the **common mapping** lives in the core: a `no_credentials` code becomes the port's own `AuthException('invalid_credentials', message)` with the native message preserved — this is the one cross-adapter semantic the core is allowed to own. Second, the adapter's **taxonomy hook** (`mapNativeError`) is consulted; if it returns a non-null exception, that wins. Third, the **core default** builds `onTyped(code, message, recoverable: false)` — the calling adapter's own exception type, non-recoverable, with the native code preserved verbatim so unknown codes are never swallowed or rewritten. The table below summarizes this precedence.

| Order | Condition | Result | Recoverable |
| -- | -- | -- | -- |
| 1 | `code == 'no_credentials'` | `AuthException('invalid_credentials', message)` | (port default) |
| 2 | `mapNativeError` returns non-null | Adapter's mapped exception | Per adapter taxonomy |
| 3 | Otherwise (fallback) | `onTyped(code, message)` | `false` |

The `recoverable` flag on every adapter-built exception comes from a **pure data set** — the adapter's `recoverableCodes`. The Android channel, for instance, declares `{user_cancelled, api_unavailable, timeout}`; its mapper is a one-liner that sets `recoverable: recoverableCodes.contains(code)`. This is FR-004 in practice: the taxonomy is data, not control flow, and the envelope contains no per-code branching beyond the single common `no_credentials` rule.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107), [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L9-L41), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L96)

## One Envelope, Four Adapters
The payoff of extracting the machinery is that each adapter's channel file collapses to delegation plus data. The Android, iOS, and macOS channels are structurally identical — same constructor shape (`invoke` + `timeout` defaulting to 30s), same `call` that instantiates a `PlatformAuthEnvelope` with the adapter's own exception constructor as `onTyped` and its mapper as `mapNativeError`, and the *only* difference is the recoverable-code set. The Firebase channel reuses the exact same `call` path and adds the event side (below). This is why the spec's success criterion demands the three adapter channel files shrink to "delegation + data" with no decode, timeout, or wrap logic remaining.

| Adapter | `onTyped` factory | Recoverable codes (data) |
| -- | -- | -- |
| Android | `AndroidAuthException.new` | `user_cancelled`, `api_unavailable`, `timeout` |
| iOS | `IosAuthException.new` | `user_cancelled`, `biometry_lockout`, `timeout` |
| macOS | `MacosAuthException.new` | `user_cancelled`, `interaction_not_allowed`, `timeout` |
| Firebase | `FirebaseAuthException` (via `_typed`) | `user_cancelled`, `network_request_failed`, `too_many_requests` |

Sources: [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L9-L41), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L9-L43), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L39), [spec.md](specs/006-platform-core/spec.md#L102-L104)

## The Event Envelope: Extending Decode to Streams
The request/response envelope handles one reply per call, but the Firebase gateway also needs the same decode-and-type discipline on a *long-lived* credential-change stream. The `ChannelListen` seam feeds `FirebaseAuthChannel.events`, which wraps the raw stream in a `StreamTransformer.fromHandlers` that mirrors the `call` pipeline's decisions event-by-event. A map event carrying an `error` sub-map is turned into a typed stream error via `_typedEvent` (which applies the same `no_credentials` → `invalid_credentials` common mapping first); a non-null, non-map event becomes a non-recoverable `malformed_response`; a `null` event passes through as the signed-out signal; and a stream-level error is rethrown if already typed (`FirebaseAuthException` or `AuthException`) or wrapped as a non-recoverable `channel_error` otherwise. The result is that the *same* four outcomes — success decode, typed error, malformed guard, transport wrap — govern both the unary and the streaming paths.

```mermaid
flowchart LR
    subgraph Call["call() — request/response"]
        CI["ChannelInvoke"] --> ENV["PlatformAuthEnvelope.call"]
        ENV --> MAP1["decoded map or null"]
    end
    subgraph Events["events() — credential stream"]
        CL["ChannelListen"] --> TR["StreamTransformer.fromHandlers"]
        TR --> MAP2["typed event or null (signed-out)"]
    end
    ENV -. "shares _typed / taxonomy" .-> TR
```

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L41-L101), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L11-L18)

## Dependency Direction and the Behavioral Contract
The envelope's placement respects a strict dependency direction: `zuraffa_auth_platform` depends on `zuraffa_auth` (for the port's `AuthException`) and never on any adapter, so the adapters can depend on the core without a cycle. The core owns no data entities of its own — the adapter exception types deliberately stay in their respective packages, because unifying them would change public API. The behavioral contract is pinned directly by the core's own test suite, which uses a fake adapter exception to prove the machinery always constructs the *caller's* type, and walks each unit path: success decode (U1), verbatim unknown codes (U2), the common `no_credentials` mapping (U3), taxonomy-as-data recoverability (U4), transport and malformed wrapping (U5), the timeout policy (U6), and already-typed pass-through (U7).

Sources: [pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L14-L14), [spec.md](specs/006-platform-core/spec.md#L67-L72), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L42-L166)

## Where to Go Next
Having seen how the envelope standardizes decode, timeout, and typed-error plumbing, continue into the pure data tables that feed its taxonomy hook in [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables). Then see the envelope in action inside a concrete adapter in [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain). To apply the pattern to a new platform, read [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe). For the streaming side of the envelope, follow the credential-change flow in [The Gateway Seam: Request/Response and Credential-Change Events](19-the-gateway-seam-request-response-and-credential-change-events).