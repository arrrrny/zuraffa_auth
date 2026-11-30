Every platform call in the Zuraffa auth fleet — Android's Credential Manager, iOS's Apple Authorization, macOS's local authorization, and Firebase's token exchange — crosses a method-channel boundary into native code, and every one of those crossings can fail in ways Dart's type system cannot see: a synchronous throw, a `PlatformException`, a malformed payload, or a native call that simply never returns. The **`zuraffa_auth_platform`** package exists to make that boundary boring. It ships a single class, `PlatformAuthEnvelope`, whose `call` method wraps one platform invocation and guarantees exactly three things: a success payload decodes to a typed map, every failure surfaces as a **typed exception built by the calling adapter's own factory**, and a call that overruns its window surfaces as a **recoverable `timeout`**. This page dissects that machinery — the injected seams, the two-phase call pipeline, the private timeout sentinel, and the factory-inversion that keeps the adapters' public exception types frozen — and shows how each adapter's taxonomy collapses to a pure data table delegating into it.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L55), [spec.md](specs/006-platform-core/spec.md#L13-L24)

## The Problem: Three Adapters, One Envelope, Zero Shared Core

Before this package existed, the channel envelope was copy-pasted. The spec that created `zuraffa_auth_platform` records the exact arithmetic: the Android and iOS channel files "differ by exactly 10 lines (the taxonomy case labels)," and macOS "was born on the same shape." The envelope logic — decode, timeout, error wrapping — was triplicated, meaning any fix to the boundary had to be made three times and could drift three ways. The extraction inverted the dependency: the machinery moved into a shared core, and each adapter's channel shrank to a constructor, a recoverable-code set, and a one-line delegation.

Sources: [spec.md](specs/006-platform-core/spec.md#L15-L24), [plan.md](specs/006-platform-core/plan.md#L5-L11)

The diagram below shows the resulting topology. The envelope sits between the pure-Dart adapter layer and the injected transport seam; the native side is never imported by any Dart package — it is reachable only through the `ChannelInvoke` function the composition root injects.

```mermaid
flowchart LR
    subgraph Dart["Pure-Dart layer"]
        P["AndroidCredentialAuthProvider<br/>IosCredentialAuthProvider<br/>MacosCredentialAuthProvider<br/>FirebaseAuthProvider"]
        C["AndroidAuthChannel / IosAuthChannel<br/>MacosAuthChannel / FirebaseAuthChannel<br/>(constructor + recoverableCodes set)"]
        E["PlatformAuthEnvelope.call<br/>decode · timeout · typed errors"]
        P --> C --> E
    end
    SEAM["ChannelInvoke<br/>(injected transport seam)"]
    E --> SEAM
    SEAM --> N["Native platform<br/>(Credential Manager · Keychain · Firebase)"]
    N -.->|"success map / error map / throw"| SEAM
```

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L7-L33), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L6-L39)

## The Four Injected Seams

The envelope owns no transport and no exception type; it is a pure function of four injected seams, each a `typedef` at the top of the single source file. This is the architectural crux of the package: **dependency injection all the way down**, so the core is simultaneously transport-agnostic (any `FutureOr`-returning function works), exception-agnostic (any factory works), and taxonomy-agnostic (any mapper, or none).

| Seam | Signature | Role |
| -- | -- | -- |
| `ChannelInvoke` | `FutureOr<Object?> Function(String method, Map<String, Object?> args)` | The request/response transport seam, moved here from the adapters |
| `ChannelListen` | `Stream<Object?> Function(String method, Map<String, Object?> args)` | The long-lived credential-change event seam (spec 007), consumed by the Firebase gateway |
| `PlatformExceptionFactory` | `Exception Function(String code, String message, {required bool recoverable})` | Builds the **calling adapter's own** typed exception (FR-002) |
| `PlatformErrorMapper` | `Exception? Function(String code, String message)` | The adapter's taxonomy hook; returning `null` falls through to the core default |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L5-L30)

The inversion encoded in `PlatformExceptionFactory` deserves emphasis because it is the constraint that shaped everything else: **the core never invents an exception type of its own**. `AndroidAuthException`, `IosAuthException`, `MacosAuthException`, and `FirebaseAuthException` remain the thrown types, each defined in its own adapter package with the identical shape — `code`, `message`, `recoverable` — so the migration was invisible to every public API and every existing test.

Sources: [android_auth_exception.dart](packages/zuraffa_auth_android/lib/src/android_auth_exception.dart#L1-L16), [ios_auth_exception.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_exception.dart#L1-L11), [macos_auth_exception.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_exception.dart#L1-L11), [plan.md](specs/006-platform-core/plan.md#L19-L21)

## Anatomy of a Call: The Two-Phase Pipeline

`PlatformAuthEnvelope.call(String method, Map<String, Object?> args)` returns `Future<Map<String, Object?>?>` and executes a strict two-phase pipeline: an **invoke phase** that runs the transport under a timeout and converts thrown failures into typed ones, followed by a **decode phase** that inspects the returned payload and converts error-shaped maps into typed failures. The flow below is the complete control path; every branch terminates either in a returned map, a returned `null`, or a typed throw.

```mermaid
flowchart TD
    A["call(method, args)"] --> B["Future.sync(invoke) .timeout(window)"]
    B -->|"throws _EnvelopeTimeout"| T["onTyped('timeout', recoverable: true)"]
    B -->|"throws AuthException"| R["rethrow unmodified"]
    B -->|"throws anything else"| CE["onTyped('channel_error', recoverable: false)"]
    B -->|"returns raw"| D{"raw == null?"}
    D -->|"yes"| N["return null"]
    D -->|"no"| M{"raw is Map?"}
    M -->|"no"| MR["onTyped('malformed_response', recoverable: false)"]
    M -->|"yes"| EM{"result['error'] is Map?"}
    EM -->|"yes"| TE["_typedError: core mapping → adapter taxonomy → default"]
    EM -->|"no"| OK["return decoded Map"]
```

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L94)

Two implementation details make this pipeline robust. First, the invocation is wrapped in `Future.sync`, which captures **synchronous** throws from the transport and funnels them into the same async error path as asynchronous ones — a native channel that throws before returning a future is handled identically to one that throws mid-flight. Second, the `on AuthException { rethrow; }` clause sits *before* the generic `catch`, so an already-typed core failure from upstream (for example, an `invalid_credentials` raised by a wrapped provider) passes through unmodified rather than being re-wrapped as a `channel_error`. Note the asymmetry this creates: only the core's `AuthException` enjoys passthrough; an *adapter* exception thrown by the transport itself falls into the generic catch and is re-wrapped through the adapter's own factory as `channel_error` — the envelope's contract is "never throws raw, always typed," and the factory re-typing is how that contract is kept.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L62-L79), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L96)

## Timeout Policy: The Private Sentinel

The envelope owns exactly one timeout: its own window, defaulting to **30 seconds** and overridable per channel. The mechanism is deliberately minimal — a private sentinel exception class, `_EnvelopeTimeout`, thrown by the `onTimeout` callback of `Future.timeout` and caught immediately by the first `on` clause, which converts it into the adapter's typed `timeout` failure with `recoverable: true`. The sentinel is `const`, private to the file, and, as its doc comment states, "never observable outside `call`" — no `runtimeType` sniffing, no string comparison, no leakage of the machinery's internals into adapter code.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L32-L37), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L63-L70)

| Timeout scenario | Outcome | Recoverable |
| -- | -- | -- |
| Call exceeds the envelope window | Adapter-typed `timeout`, message "The platform call exceeded the timeout window." | `true` |
| Native side itself reports a `timeout` code | Flows through the adapter's taxonomy like any native code | per adapter set |
| Default window | 30 seconds (`Duration(seconds: 30)`) | — |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L54-L70), [spec.md](specs/006-platform-core/spec.md#L49-L53)

The spec is explicit that the core owns *only* this envelope window: a native `timeout` error code is not special-cased in the core but "ride[s] the recoverable semantics through the adapter's recoverable set" — which is why `timeout` appears in all four adapters' recoverable-code sets. The timeout is also a composition-root concern: every `register*AuthDependencies` function accepts an optional `Duration? timeout` and, when given, rebuilds the channel with the same `invoke` but the overridden window, so a host app can tighten or loosen the policy without touching adapter internals.

Sources: [spec.md](specs/006-platform-core/spec.md#L114-L117), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L31), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L35)

## Typed-Error Plumbing: Precedence, Wrapping, and the Core Mapping

When the decode phase finds an `error` map in the payload, `_typedError` resolves it through a strict three-tier precedence chain. This ordering is the entire "common mapping lives in the core" requirement (FR-003) expressed as code: the core's own `no_credentials` normalization is evaluated **first**, the adapter's taxonomy **second**, and a non-recoverable default **last**.

```mermaid
flowchart TD
    A["error map: {code, message}"] --> B{"code == 'no_credentials'?"}
    B -->|"yes"| C["AuthException('invalid_credentials', nativeMessage)<br/>— core mapping, FR-003"]
    B -->|"no"| D["mapNativeError?.call(code, message)"]
    D -->|"returns non-null"| E["adapter-typed exception<br/>(recoverable per adapter set)"]
    D -->|"null / absent"| F["onTyped(code, message, recoverable: false)<br/>— unknown code preserved verbatim"]
```

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107)

Three properties of this chain are load-bearing. **The native message is preserved** through the `no_credentials` mapping — only the code is normalized, so debugging information survives the translation. **Unknown codes are preserved verbatim** and default to non-recoverable: a native code the adapter has never heard of still surfaces with its original `code` string (defaulting to `'unknown'` only when the payload omits one), which means a new native failure mode degrades gracefully instead of crashing the taxonomy. And **the adapter's mapper is optional**: an envelope built without `mapNativeError` routes everything except `no_credentials` straight to the factory default.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L99-L106)

The complete failure taxonomy of the envelope, as verifiable from the code and pinned by the test suite:

| Failure origin | Code | Recoverable | Built by |
| -- | -- | -- | -- |
| Envelope timeout window exceeded | `timeout` | `true` | `onTyped` (adapter factory) |
| Transport throws (non-`AuthException`) | `channel_error` | `false` | `onTyped` (adapter factory) |
| Payload is not a map | `malformed_response` | `false` | `onTyped` (adapter factory) |
| Native error map, code `no_credentials` | `invalid_credentials` | — (core `AuthException`) | core, message preserved |
| Native error map, code in adapter set | native code | `true` | `mapNativeError` (adapter) |
| Native error map, unknown code | native code verbatim | `false` | `onTyped` (adapter factory) |
| Transport throws `AuthException` | unchanged | — | rethrown unmodified |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L107)

## The Adapter Side: Taxonomy as a Pure Data Table

With the machinery extracted, each adapter channel collapses to a constructor, a `static const Set<String> recoverableCodes`, and a delegation that constructs a fresh `PlatformAuthEnvelope` per call — the envelope is a `const`-constructible value object, so per-call construction is free. The mapper is a one-liner: `recoverableCodes.contains(code)`. The full fleet's taxonomies, each a pure data set differing only in its labels:

| Channel | Recoverable codes | Notes |
| -- | -- | -- |
| `AndroidAuthChannel` | `user_cancelled`, `api_unavailable`, `timeout` | `crypto_failed` and unknown codes stay non-recoverable |
| `IosAuthChannel` | `user_cancelled`, `biometry_lockout`, `timeout` | `keychain_unavailable` stays non-recoverable |
| `MacosAuthChannel` | `user_cancelled`, `interaction_not_allowed`, `timeout` | `keychain_unavailable`, `entitlement_missing` stay non-recoverable |
| `FirebaseAuthChannel` | `user_cancelled`, `network_request_failed`, `too_many_requests` | Also implements the `ChannelListen` event envelope for the credential-change stream |

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L9-L40), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L9-L40), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L9-L41), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L39)

The delegation itself is uniform across the fleet — this is the Android channel in full, and the iOS, macOS, and Firebase request/response paths are structurally identical:

```dart
Future<Map<String, Object?>?> call(String method, Map<String, Object?> args) =>
    PlatformAuthEnvelope(
      invoke: invoke,
      timeout: timeout,
      onTyped: AndroidAuthException.new,
      mapNativeError: _mapNativeError,
    ).call(method, args);
```

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L27-L40)

At the composition root, the wiring has one deliberate guard: when no channel is injected, the register function substitutes a channel whose `invoke` throws a typed `channel_not_wired` exception (non-recoverable), so a misconfigured app fails with a precise, typed diagnosis at first use rather than a null-pointer at startup. The `zuraffa_auth_platform` package itself sits at the bottom of the dependency graph — every adapter plus Firebase depends on it (`^7.6.1` in the federated-monorepo convention), and it depends only on `zuraffa_auth` for the `AuthException` type.

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L31), [pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L12-L14)

## Verification: The U1–U7 Contract Suite

The envelope's behavior is pinned directly by `platform_auth_envelope_test.dart`, which drives the machinery through a fake adapter-shaped exception factory (`_FakeAdapterException`) and an Android-style taxonomy — proving the machinery always constructs the *caller's* type. The suite is organized as seven unit groups plus an explicit contract test, each mapping to a functional requirement:

| Group | Verifies | Requirement |
| -- | -- | -- |
| U1 | Success decode: map passes through; `null` payload returns `null` | FR-001 |
| U2 | Unknown native codes preserved verbatim, non-recoverable | FR-001, FR-004 |
| U3 | `no_credentials` → typed `invalid_credentials`, message preserved | FR-003 |
| U4 | Adapter taxonomy is data: recoverable-set codes map `recoverable: true` | FR-004 |
| U5 | Transport failures wrap: `channel_error`; non-map payload → `malformed_response` | FR-001 |
| U6 | Timeout policy: past-window call → recoverable `timeout`; default is 30 s | FR-001 |
| U7 | Already-typed `AuthException` from the transport is rethrown unmodified | FR-002 |
| contract:A1 | The declared envelope contract: never throws raw, always typed | FR-001 |

Sources: [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L8-L40), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L43-L184)

The migration's regression proof is structural rather than declarative: the spec forbids editing any adapter test file, so the android/ios/macos suites passing **byte-for-byte unchanged** is the evidence that the extraction changed no behavior. The plan records the verification as `git diff master -- packages/*/test/` being empty.

Sources: [spec.md](specs/006-platform-core/spec.md#L28-L33), [plan.md](specs/006-platform-core/plan.md#L23-L27)

## Reading Next

The envelope is the shared spine of the platform adapter layer, and this page deliberately stops at its boundaries. To see the taxonomy tables that feed `mapNativeError` examined as pure data in their own right — including the recoverability matrix per platform — continue to [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables). For the full anatomy of the three platform adapters that delegate into this envelope, read [Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple-Authorization Provider and Keychain Accessibility Policy](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain). To build a new adapter on this core, the constructor-plus-set recipe is in [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](18-adding-a-fourth-adapter-the-constructor-plus-set-recipe). Finally, the `ChannelListen` event seam introduced here is consumed and extended by the Firebase gateway — see [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events).