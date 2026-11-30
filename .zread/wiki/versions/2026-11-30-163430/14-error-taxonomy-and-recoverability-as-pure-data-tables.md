This page dissects one of the most elegant decisions in the Zuraffa federated adapter family: **recoverability is not computed by branching logic but read from a `static const Set<String>`**. Each platform adapter reduces its entire native error taxonomy to a single immutable set of recoverable codes, and the shared envelope resolves every failure by set membership. The result is a taxonomy that is auditable at a glance, testable as data, and cheap to extend — a fourth adapter needs no envelope code of its own, only a set. We examine the three shipped tables, the resolution precedence that governs them, the envelope-synthesized codes that sit outside the tables, and the factory seam that keeps every failure typed to the calling adapter.

## The Core Insight: Recoverability as Set Membership
The foundational move is that an adapter's error taxonomy is expressed as **one `static const` set of the native codes that should be treated as recoverable**, and nothing more. There is no `switch`, no per-code constructor, no map of code-to-exception. Recoverability is a pure predicate — `recoverableCodes.contains(code)` — and every code not present in the set is, by construction, non-recoverable and preserved verbatim. This inverts the usual defensive default: instead of enumerating the fatal cases, an adapter enumerates only the *forgivable* ones, and the closed-world assumption handles the rest. The Android channel states the contract directly in its doc comment — native codes in the set map recoverable, everything else (including `crypto_failed` and unknown codes) is non-recoverable and preserved verbatim, while `no_credentials` is remapped earlier by the core.
Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L7-L17)

The consequence is that the taxonomy's entire semantic surface is a compile-time constant that a reader can verify without executing a single line. The mapper function itself is trivial and identical across all three adapters — it constructs the adapter's own typed exception and delegates the boolean to set membership. Because the set is `const`, the recoverability of every known code is fixed at compile time and cannot drift at runtime.
Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L35-L40)

```mermaid
flowchart TD
    A["Native error payload<br/>{code, message}"] --> B{"code == no_credentials?"}
    B -->|yes| C["Core default<br/>AuthException('invalid_credentials')<br/>message preserved"]
    B -->|no| D{"mapNativeError(code, message)"}
    D --> E{"recoverableCodes.contains(code)?"}
    E -->|yes| F["Adapter typed exception<br/>recoverable: true"]
    E -->|no| G["Adapter typed exception<br/>recoverable: false<br/>code preserved verbatim"]
    C -.-> H["FR-003 core mapping"]
    F -.-> I["FR-004 pure data table"]
    G -.-> I
```
The diagram above traces the full resolution path a native error payload takes: the core intercepts `no_credentials` first, and every other code falls through to the adapter's set-membership test, where membership alone decides the recoverable flag.

## The Three Adapter Tables
The shipped family expresses three distinct taxonomies as three distinct sets, and the differences are precisely the platform-specific failure modes each OS surfaces. The tables are deliberately minimal — each contains the universal `user_cancelled` and `timeout`, plus exactly one platform-characteristic code. This is the entire taxonomy; there is no hidden state.

| Adapter | Recoverable set (the whole taxonomy) | Platform-characteristic code | Non-recoverable by default |
| --- | --- | --- | --- |
| **Android** | `user_cancelled`, `api_unavailable`, `timeout` | `api_unavailable` (Credential Manager outage) | `crypto_failed`, unknown codes |
| **iOS** | `user_cancelled`, `biometry_lockout`, `timeout` | `biometry_lockout` (biometric lockout) | `keychain_unavailable`, unknown codes |
| **macOS** | `user_cancelled`, `interaction_not_allowed`, `timeout` | `interaction_not_allowed` (LocalAuthorization) | `keychain_unavailable`, `entitlement_missing`, unknown codes |

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L13-L17), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L10-L17), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L10-L18)

The spec that governs this feature (006-platform-core, FR-004) pins these exact tables as the normative contract, which means the taxonomy is not an implementation accident but a documented, frozen surface. The same requirement mandates that codes in the set map to `recoverable: true` and everything else to `recoverable: false` with the code preserved verbatim — the closed-world rule stated as a requirement rather than left to code inspection.
Sources: [spec.md](specs/006-platform-core/spec.md#L54-L61)

## Envelope-Synthesized Codes Versus Native Codes
Not every failure code originates from the native side. The shared envelope synthesizes four of its own outcomes, and it is essential to distinguish these from the adapter-table codes because they never pass through `recoverableCodes` — their recoverability is fixed by the envelope itself. The following table separates the two code universes and pins each synthesized code's recoverability, which is the single most common source of confusion when reasoning about the taxonomy.

| Code | Origin | Recoverable | Reason |
| --- | --- | --- | --- |
| `timeout` | Envelope (own window) | **true** | A call past the timeout window is inherently retryable |
| `channel_error` | Envelope (thrown transport) | **false** | A non-typed thrown failure is treated as fatal |
| `malformed_response` | Envelope (non-map payload) | **false** | A structurally invalid payload cannot be trusted |
| `invalid_credentials` | Core (`no_credentials` remap) | n/a (`AuthException`) | Credentials rejected; carries no recoverable flag |
| `empty_response` | Provider (`_invoke` null) | **false** | A null platform payload is a hard failure |
| *(any table code)* | Native → adapter set | set membership | `contains(code)` decides the flag |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L94), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L76-L89)

A subtle but load-bearing detail: the envelope's own `timeout` and the native `timeout` code are *different* code paths that happen to share a string. The envelope synthesizes `timeout` as recoverable directly; a native `timeout` code, by contrast, rides the adapter's recoverable set (which is why all three tables include `timeout`). FR-003 spells out this duality explicitly — native `timeout` codes ride recoverable semantics through the adapter's set, while the core owns only the envelope's own timeout window.
Sources: [spec.md](specs/006-platform-core/spec.md#L49-L53)

## The Resolution Pipeline and Its Precedence
The envelope's `_typedError` method encodes a strict three-tier precedence that must be read in order, because an earlier tier short-circuits the later ones. First, `no_credentials` is intercepted and rewritten to the core `AuthException('invalid_credentials', message)` with the native message preserved — this is the FR-003 common mapping and it is evaluated *before* the adapter ever sees the code. Second, the adapter's `mapNativeError` hook runs, applying the recoverable-set table. Third, if the adapter's mapper returns null (a fall-through), the envelope constructs a non-recoverable failure via the factory with the code preserved verbatim. This ordering guarantees that the cross-platform `no_credentials` normalization can never be shadowed by an adapter table, while still letting adapters own every other code.
Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107)

The factory seam is what makes this pipeline adapter-agnostic. The envelope never names a concrete exception type; it holds a `PlatformExceptionFactory` (`onTyped`) and a `PlatformErrorMapper` (`mapNativeError`), both injected by the caller. FR-002 requires that the machinery always constructs the *calling adapter's own* exception type, so the adapters' public types are frozen — the core invents no exception of its own. This is why the same envelope code serves Android, iOS, and macOS without a single conditional.
Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L20-L30), [spec.md](specs/006-platform-core/spec.md#L45-L48)

```mermaid
flowchart LR
    subgraph Envelope["PlatformAuthEnvelope.call"]
        T1["on _EnvelopeTimeout"] --> R1["timeout · recoverable:true"]
        T2["on AuthException"] --> R2["rethrow unmodified"]
        T3["catch (e)"] --> R3["channel_error · recoverable:false"]
        T4["non-map payload"] --> R4["malformed_response · recoverable:false"]
        T5["error map present"] --> TE["_typedError"]
    end
    subgraph TE["_typedError precedence"]
        P1{"no_credentials?"} -->|yes| PX["AuthException invalid_credentials"]
        P1 -->|no| P2{"mapNativeError != null?"}
        P2 -->|yes| P3["adapter set membership"]
        P2 -->|no| P4["onTyped · recoverable:false"]
    end
```
The diagram lays the two layers side by side: the outer `call` handles thrown and structural failures with fixed recoverability, while the inner `_typedError` applies the three-tier precedence for error-map payloads.

## Provider-Level Codes Above the Envelope
One tier above the envelope, the providers themselves synthesize two additional non-recoverable codes that never touch the taxonomy at all. When `_invoke` receives a `null` payload it throws `empty_response` (recoverable: false), and when a credential payload lacks a `subject` or `accessToken` it throws `malformed_response` (recoverable: false). These are hard structural failures detected after decoding, and they are constructed directly as the adapter's typed exception rather than routed through the envelope's mapper — a deliberate separation between "the platform call failed" (envelope) and "the platform call succeeded but the payload is unusable" (provider).
Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L38-L45), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L96-L104)

The sign-out path is the deliberate exception to all of this: it wraps its channel call in a bare `try/catch (_) {}` that swallows every failure, typed or transport, because best-effort revocation must never throw. This is the one place where the taxonomy is intentionally bypassed — a design choice that mirrors the `AuthProvider.signOut` contract's "never throws" guarantee.
Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L64-L74), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L61-L62)

## Verification: The Table as Testable Data
Because the taxonomy is a pure data set, the envelope's test suite mirrors it as a literal `const` set and proves the semantics by iterating over it — the test does not re-implement branching logic, it reads the same table. The suite's U4 group loops over `user_cancelled`, `api_unavailable`, and `timeout` and asserts each maps to `recoverable: true`, while U2 proves an unknown code (`totally_new_code`) surfaces non-recoverable with its code and message preserved verbatim. U3 pins the `no_credentials` → `invalid_credentials` core remap, and U6 confirms the envelope's own timeout is recoverable with a 30-second default. This is the payoff of the data-table design: the test table and the production table are the same shape, so the verification is a direct reading of the contract rather than a re-derivation of it.
Sources: [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L21-L40), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L61-L108)

The migration that introduced this design is itself the strongest evidence of its correctness: the android/ios/macos suites pass byte-for-byte unchanged because the refactor was behavior-invisible by construction — the taxonomy case labels were lifted into sets without altering a single recoverability decision. SC-002 of the spec makes this a measurable success criterion, and it holds precisely because a set-membership predicate is semantically identical to the `switch` it replaced.
Sources: [spec.md](specs/006-platform-core/spec.md#L28-L33), [spec.md](specs/006-platform-core/spec.md#L96-L104)

## Extending the Taxonomy
The design's terminal test is the fourth-adapter scenario: adopting the core requires only a constructor plus a recoverable-code set, with no envelope logic of the adapter's own. The platform README demonstrates this with a `WebAuthChannel` whose entire taxonomy is `{'user_cancelled', 'timeout'}` and whose `call` is a single delegation to `PlatformAuthEnvelope`. Adding a platform is therefore an act of *declaring data*, not writing control flow — the recoverability of every code is decided by whether it appears in the set, and the envelope handles decode, wrapping, timeout, and the `no_credentials` remap uniformly.
Sources: [README.md](packages/zuraffa_auth_platform/README.md#L8-L28), [spec.md](specs/006-platform-core/spec.md#L32-L33)

## Where to Go Next
Having established how the taxonomy is encoded and resolved, the natural next step is to see the machinery that consumes these tables in full — the decode, timeout, and typed-error plumbing of the shared envelope, covered in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing). To then walk the complete recipe for wiring a new adapter's constructor-plus-set, continue to [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](18-adding-a-fourth-adapter-the-constructor-plus-set-recipe). For the concrete per-platform store and provider behavior that sits above these tables, see [Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple-Authorization Provider and Keychain Accessibility Policy](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain).