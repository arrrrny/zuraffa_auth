Every platform adapter in the `zuraffa_auth` family faces the same problem: a native or plugin failure arrives as an opaque string code, and the caller needs to know two things — *what* went wrong (a stable machine-readable code) and *whether retrying makes sense* (a recoverability bit). Rather than scattering `if`/`switch` ladders across four adapters, the family reduces this decision to **pure, immutable data**: a shared envelope owns the structural classifications, and each adapter contributes nothing more than a `const Set<String>` of recoverable codes. This page documents that two-layer taxonomy, the exact classification order, the per-adapter data tables, and the Firebase protocol-code normalization that feeds them.

## The Two-Layer Taxonomy Model

The taxonomy is split across two responsibilities. The **core envelope** (`PlatformAuthEnvelope`) owns the classifications that are structural to *any* channel — transport crashes, malformed payloads, timeouts, and the one cross-adapter semantic mapping (`no_credentials`). Each **adapter** owns only a *data table*: the set of native codes that should be treated as recoverable. The envelope never invents an exception type; it calls back into the adapter's own factory so the public exception types never change. This is the FR-002/FR-003/FR-004 contract from the platform-core spec.

```mermaid
flowchart TD
    A["Platform call returns"] --> B{"raw is null?"}
    B -->|yes| C["return null (signed-out / empty)"]
    B -->|no| D{"raw is a Map?"}
    D -->|no| E["malformed_response · recoverable: false"]
    D -->|yes| F{"result['error'] is a Map?"}
    F -->|no| G["success: return decoded map"]
    F -->|yes| H["_typedError(code, message)"]
    H --> I{"code == no_credentials?"}
    I -->|yes| J["AuthException invalid_credentials (core, FR-003)"]
    I -->|no| K{"mapNativeError returns non-null?"}
    K -->|yes| L["adapter taxonomy: code in recoverable set?"]
    L -->|in set| M["adapter exception · recoverable: true"]
    L -->|not in set| N["adapter exception · recoverable: false (verbatim)"]
    K -->|null| O["onTyped default · recoverable: false"]
    P["transport throws / times out"] --> Q{"timeout?"}
    Q -->|yes| R["timeout · recoverable: true"]
    Q -->|no| S["channel_error · recoverable: false"]
```

The diagram makes the resolution order explicit: the core's `no_credentials` mapping is evaluated **before** the adapter's taxonomy, and the adapter's `mapNativeError` hook is given first refusal on everything else, falling through to a non-recoverable default only when it returns `null`. The three transport-level outcomes (`timeout`, `channel_error`, `malformed_response`) bypass the taxonomy entirely because they are properties of the channel, not of the native platform.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L107), [spec.md](specs/006-platform-core/spec.md#L45-L61)

## The Core Envelope's Built-in Classifications

Four outcomes are decided inside `PlatformAuthEnvelope.call` and are therefore identical across every adapter. A call that exceeds the timeout window is converted from a private `_EnvelopeTimeout` sentinel into a **recoverable** `timeout`; a thrown non-typed failure is wrapped as **non-recoverable** `channel_error`; a non-map success payload becomes **non-recoverable** `malformed_response`; and an already-typed `AuthException` from the transport is rethrown unmodified so upstream semantics survive. The sentinel is deliberately private so the timeout mechanism is never observable outside `call`.

| Envelope outcome | Trigger | Code | Recoverable | Built by |
|---|---|---|---|---|
| Success | `raw` is a map with no `error` | — (returns map) | — | envelope |
| Empty | `raw == null` | — (returns `null`) | — | envelope |
| Timeout | call exceeds `timeout` (default 30s) | `timeout` | **true** | `onTyped` factory |
| Transport crash | non-typed throw | `channel_error` | false | `onTyped` factory |
| Malformed | non-map payload | `malformed_response` | false | `onTyped` factory |
| Already typed | transport throws `AuthException` | (unchanged) | (unchanged) | rethrown |
| No credentials | error code `no_credentials` | `invalid_credentials` | — | core → `AuthException` |

The `no_credentials` row is the single cross-adapter semantic mapping (FR-003): the native message is preserved verbatim while the code is rewritten to the port's `invalid_credentials`, so a caller catching `AuthException` sees one consistent contract regardless of platform. The exception factory and mapper are injected as the `PlatformExceptionFactory` and `PlatformErrorMapper` typedefs, which is what keeps the core free of any adapter-specific type.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L22-L55), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L65-L107), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L89-L120)

## The Adapter Recoverable-Code Sets (Pure Data Tables)

Each adapter's entire taxonomy is a single `static const Set<String> recoverableCodes` plus a one-line mapper that checks membership. There is no branching logic, no per-code handler — adding a recoverable code is a data edit, not a code change. The sets differ only in the platform-specific codes they admit; all three native adapters include `timeout` so a native timeout code rides the recoverable semantics through the shared set.

| Adapter | Recoverable codes (data table) | Non-recoverable examples (verbatim) | Mapper |
|---|---|---|---|
| **Android** | `user_cancelled`, `api_unavailable`, `timeout` | `crypto_failed`, unknown codes | `_mapNativeError` |
| **iOS** | `user_cancelled`, `biometry_lockout`, `timeout` | `keychain_unavailable`, unknown codes | `_mapNativeError` |
| **macOS** | `user_cancelled`, `interaction_not_allowed`, `timeout` | `keychain_unavailable`, `entitlement_missing`, unknown codes | `_mapNativeError` |
| **Firebase** | `user_cancelled`, `network_request_failed`, `too_many_requests` (+ envelope `timeout`) | provider-specific codes, unknown codes | `_mapNativeError` |

The mapper is identical in shape across all four — `recoverable: recoverableCodes.contains(code)` — which means the *only* thing that distinguishes an Android adapter from an iOS adapter is the contents of one `const` set. This is the concrete realization of FR-004: "each adapter's taxonomy MUST be a pure data table." The Firebase channel additionally inherits `timeout` from the envelope rather than listing it, because its recoverable set is defined at the protocol-code layer and the envelope's timeout path fires before the taxonomy is consulted.

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L13-L40), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L13-L40), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L14-L41), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L14-L18)

## The Typed Exception Shape

Every adapter's failure is a minimal immutable value object carrying exactly three fields — `code`, `message`, and `recoverable` — with a `toString` that surfaces all three for logs. The shape is uniform across `AndroidAuthException`, `IosAuthException`, `MacosAuthException`, and `FirebaseAuthException`; only the class name changes. Because the envelope constructs these via the injected factory, the adapter's public type is the single source of truth for what callers catch.

| Exception type | Fields | Recoverable semantics |
|---|---|---|
| `AndroidAuthException` | `code`, `message`, `recoverable` | from Android set |
| `IosAuthException` | `code`, `message`, `recoverable` | from iOS set |
| `MacosAuthException` | `code`, `message`, `recoverable` | from macOS set |
| `FirebaseAuthException` | `code`, `message`, `recoverable` | from Firebase set + envelope |

The Firebase exception documents its own code vocabulary in a doc comment — `user_cancelled`, `network_request_failed`, `too_many_requests`, `timeout`, `malformed_response`, `channel_error`, `channel_not_wired`, or a provider-specific code preserved verbatim — which doubles as the canonical list of what a Firebase caller may branch on. The `channel_not_wired` code is produced by the composition root when no channel is injected, extending the same taxonomy to a wiring-time failure.

Sources: [android_auth_exception.dart](packages/zuraffa_auth_android/lib/src/android_auth_exception.dart#L2-L16), [ios_auth_exception.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_exception.dart#L2-L11), [macos_auth_exception.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_exception.dart#L2-L11), [firebase_auth_exception.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_exception.dart#L3-L26)

## Firebase Protocol Code Normalization

The Firebase adapter has an extra translation layer because its errors originate from three third-party plugins whose native codes are dashed (`network-request-failed`) or enum-based. The `FirebasePluginsGateway.protocolCode` static method normalizes every plugin error into the channel's snake_case protocol vocabulary *before* the taxonomy ever sees it. Firebase's dashed network/rate-limit/cancellation codes are rewritten, Apple and Google cancellations collapse to `user_cancelled`, and anything unrecognized is preserved verbatim; a completely unknown error type falls back to `provider_error`. The gateway itself never throws a protocol failure — it returns an `{'error': {'code', 'message'}}` payload that the channel surfaces typed.

| Plugin error | Normalized protocol code | Recoverable |
|---|---|---|
| `FirebaseAuthException('network-request-failed')` | `network_request_failed` | true |
| `FirebaseAuthException('too-many-requests')` | `too_many_requests` | true |
| `FirebaseAuthException('user-cancelled')` | `user_cancelled` | true |
| `SignInWithAppleAuthorizationException(canceled)` | `user_cancelled` | true |
| `GoogleSignInException(canceled)` | `user_cancelled` | true |
| any other `FirebaseAuthException` | (dashed code verbatim) | false |
| unrecognized error type | `provider_error` | false |

This normalization is what allows the Firebase recoverable set to stay a pure three-element table: the messy plugin-specific spellings are collapsed upstream, so the data table only ever matches clean protocol codes. The `no_credentials` case is produced directly by the gateway's `_refreshToken` when there is no current Firebase user, and is then mapped to `invalid_credentials` by the core exactly as on the native adapters.

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L54-L96), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L129-L157), [spec.md](specs/007-firebase-auth-provider/spec.md#L102-L111)

## The Credential-Stream Event Envelope

The taxonomy is not limited to request/response calls. The Firebase channel's `events` method applies the *same* classification to the long-lived credential-change stream through a `StreamTransformer`. A map event carrying an `error` payload is converted with the same `no_credentials` precedence and recoverable-set membership as a call; a non-map, non-null event becomes non-recoverable `malformed_response`; and a transport error that is not already a `FirebaseAuthException` or `AuthException` is wrapped as non-recoverable `channel_error`. Already-typed errors pass through untouched, mirroring the request path's rethrow rule.

| Stream event shape | Result | Recoverable |
|---|---|---|
| `null` | signed-out emission (`sink.add(null)`) | — |
| map without `error` | decoded credential emission | — |
| map with `error.code == no_credentials` | `AuthException invalid_credentials` | — |
| map with recoverable error code | `FirebaseAuthException` | true |
| map with other error code | `FirebaseAuthException` (verbatim) | false |
| non-map, non-null | `malformed_response` | false |
| transport error (untyped) | `channel_error` | false |

Because the stream and the call share `_mapNativeError`, `_typed`, and the `no_credentials` precedence, a consumer's `onError` handler sees one consistent taxonomy whether the failure arrived on a one-shot sign-in or on the live credential feed.

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L42-L101)

## Why Pure Data: Verification and Extension

The payoff of encoding recoverability as data is that it is trivially verifiable and trivially extensible. The platform-core suite proves the machinery with a fake adapter whose taxonomy is itself a `const` set, iterating over the recoverable codes and asserting `recoverable: true` for each, while asserting unknown codes stay verbatim and non-recoverable. The Firebase suite is table-driven over a map literal of `{code: isTrue}` entries, generating one test per recoverable code. Adding a fourth adapter (web, windows) requires only a constructor, a recoverable set, and delegation — no envelope code of its own — which is the explicit FR-005/extension contract.

| Property | Consequence |
|---|---|
| Taxonomy is `const` data | No branching logic to test; membership is the test |
| Envelope owns structure | `timeout`/`channel_error`/`malformed_response` consistent everywhere |
| Adapter owns only the set | New adapter = constructor + set + delegation |
| Core builds adapter's type | Public exception types never change (FR-002) |
| `no_credentials` in core | One `invalid_credentials` contract across platforms (FR-003) |

This separation is why the same `PlatformAuthEnvelope` can serve four adapters with four different exception types and four different recoverable sets without a single conditional in the shared code. The taxonomy is data; the machinery is generic; the only per-adapter artifact is a `const Set<String>`.

Sources: [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L21-L108), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L91-L144), [spec.md](specs/006-platform-core/spec.md#L54-L66)

## Where to Go Next

Having established how failures are classified and made recoverable, the natural next step is to see how a concrete adapter consumes this taxonomy end-to-end. Continue with [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), or [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain). To see the recoverability bit actually drive retry behavior, read [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out). For the shared envelope mechanics that this taxonomy plugs into, see [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing).