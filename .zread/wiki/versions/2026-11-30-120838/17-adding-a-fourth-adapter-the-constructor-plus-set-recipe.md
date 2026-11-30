The zuraffa_auth family already ships three platform adapters — Android, iOS, and macOS — that are structurally identical down to their file layout, their channel construction, and their dependency-injection wiring. That identity is not an accident; it is a **repeatable recipe**. This page extracts that recipe into a single, ordered procedure for authoring a fourth adapter (a hypothetical `zuraffa_auth_windows`, `zuraffa_auth_web`, or any new target), and names its two irreducible phases: the **constructor** step that builds a fail-closed, timeout-aware channel, and the **set** step that registers the provider and store as lazy singletons over that one channel. The scope here is the *authoring procedure and its invariants* — the per-adapter specifics live in their own pages, and the shared envelope internals live in the platform-core page.

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L16-L52), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L44), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L49)

## The Invariant Five-File Anatomy

Every adapter in the family is a pure-Dart package with the same six source files plus a barrel, and the recipe's first move is to reproduce that skeleton exactly. The files divide along a strict dependency gradient: value objects and typed failures sit at the bottom (importing nothing from the package), the channel sits above them (importing the shared `zuraffa_auth_platform` envelope), the provider and store sit above the channel (importing the port contracts from `zuraffa_auth` and `zuraffa_session`), and the composition root sits at the top importing all of them. Because the gradient is acyclic, each file has exactly one reason to change, and the fourth adapter inherits the same clean layering the first three enjoy.

```mermaid
graph TD
    subgraph Barrel["Public Surface"]
        B["zuraffa_auth_&lt;target&gt;.dart<br/>(barrel exports)"]
    end
    subgraph Composition["Composition Root"]
        Reg["register&lt;Target&gt;AuthDependencies<br/>(constructor + set)"]
    end
    subgraph Domain["Domain & Persistence"]
        Prov["&lt;Target&gt;CredentialAuthProvider<br/>implements AuthProvider"]
        Store["&lt;Target&gt;SessionStore<br/>implements SessionPort"]
    end
    subgraph Transport["Transport Seam"]
        Chan["&lt;Target&gt;AuthChannel<br/>(recoverableCodes + timeout)"]
        Env["PlatformAuthEnvelope<br/>(zuraffa_auth_platform)"]
    end
    subgraph Values["Value Objects & Failures"]
        Ctx["&lt;Target&gt;AuthContext"]
        Exc["&lt;Target&gt;AuthException"]
    end
    B --> Reg
    B --> Prov
    B --> Store
    B --> Chan
    B --> Ctx
    B --> Exc
    Reg -->|"construct wired channel"| Chan
    Reg -->|"set AuthProvider"| Prov
    Reg -->|"set SessionPort"| Store
    Prov --> Chan
    Store --> Chan
    Chan --> Env
    Prov --> Ctx
    Store --> Ctx
    Env -->|"builds typed failures"| Exc
```

The table below maps each file to its single responsibility and the "slot" it fills in the recipe; the fourth adapter author fills the same slots with target-specific data, never new structure.

| File | Responsibility | Recipe slot |
| -- | -- | -- |
| `<target>_auth_context.dart` | Immutable app-identity metadata merged into every request | Value object (bottom of gradient) |
| `<target>_auth_exception.dart` | Typed native failure `(code, message, recoverable)` | Typed failure (bottom of gradient) |
| `<target>_auth_channel.dart` | `recoverableCodes` data set + delegation to `PlatformAuthEnvelope` | Transport seam |
| `<target>_credential_auth_provider.dart` | `AuthProvider` implementation over the channel | Domain port |
| `<target>_session_store.dart` | `SessionPort` implementation over the channel | Persistence port |
| `register.dart` | Constructor-plus-set composition root | Composition root (top) |
| `zuraffa_auth_<target>.dart` | Barrel re-exporting the six files | Public surface |

Sources: [zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L1-L11), [plan.md](specs/005-macos-auth-adapter/plan.md#L26-L38), [macos_auth_context.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_context.dart#L1-L8)

## The Constructor Step: Fail-Closed Channel and Timeout Application

The first phase of the recipe builds the `wired` channel inside the registration function, and it is a single nested ternary with three mutually exclusive branches. When the caller injects no channel, the recipe constructs a **fail-closed** channel whose `invoke` throws a typed, non-recoverable `channel_not_wired` exception — the adapter is usable but every call fails loudly rather than crashing at a null dereference. When a channel is injected but no timeout override is given, the injected channel is used verbatim. When both are present, the recipe **reconstructs** the channel from the injected `invoke` and the override `timeout` — this is the "plus-set" half of the constructor step: construct a fresh channel and set its timeout window.

```mermaid
flowchart TD
    A["register&lt;Target&gt;AuthDependencies(getIt, {channel, context, timeout})"] --> B{"channel == null?"}
    B -->|"yes"| C["Construct fail-closed channel<br/>invoke throws channel_not_wired<br/>(recoverable: false)"]
    B -->|"no"| D{"timeout == null?"}
    D -->|"yes"| E["Use injected channel as-is"]
    D -->|"no"| F["Reconstruct channel<br/>(invoke: channel.invoke, timeout: timeout)"]
    C --> G["wired channel"]
    E --> G
    F --> G
    G --> H["Proceed to the Set step"]
```

The three branches are not stylistic; each closes a distinct failure mode, and the table below states the condition, the produced channel, and the guarantee it buys. The fail-closed default is what lets a host wire the composition root before the native embedder exists — a documented protocol, not a dependency — while still surfacing a typed error instead of a `Null check operator` crash.

| Branch | Condition | Produced `wired` channel | Guarantee |
| -- | -- | -- | -- |
| Fail-closed | `channel == null` | New channel; `invoke` throws `<Target>AuthException('channel_not_wired', …, recoverable: false)` | Usable composition root; every call fails typed, never null-crashes |
| Pass-through | `channel != null`, `timeout == null` | The injected channel instance | Caller's channel (and its own default 30s window) honored verbatim |
| Reconstruct | `channel != null`, `timeout != null` | `Channel(invoke: channel.invoke, timeout: timeout)` | Injected timeout applied without mutating the caller's channel |

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L23-L37), [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L22-L25), [macos_auth_exception.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_exception.dart#L1-L12)

## The Set Step: Two Lazy Singletons over One Wired Channel

The second phase consumes the `wired` channel and performs exactly two registrations on the provided `GetIt`: the credential provider bound to the `AuthProvider` port, and the session store bound to the `SessionPort` port. Both are `registerLazySingleton`, so nothing is constructed until first resolution, and both receive the **same** `wired` instance — the identity guarantee that a sign-in and the subsequent session write travel over one channel with one timeout. The provider and store also receive a *resolved* context (the injected one, or a `const` `unknown` placeholder) and, where the target declares a flavor (macOS's `dataProtection`, iOS's `policy`), that flavor is threaded into both registrations so the value objects stay consistent across the pair.

```mermaid
flowchart LR
    subgraph Inputs["Resolved Inputs"]
        W["wired channel"]
        C["resolved context<br/>(injected or unknown placeholder)"]
        F["flavor / policy<br/>(if the target declares one)"]
    end
    subgraph GetIt["GetIt container"]
        R1["registerLazySingleton&lt;AuthProvider&gt;<br/>&lt;Target&gt;CredentialAuthProvider"]
        R2["registerLazySingleton&lt;SessionPort&gt;<br/>&lt;Target&gt;SessionStore"]
    end
    W --> R1
    W --> R2
    C --> R1
    C --> R2
    F --> R1
    F --> R2
    R1 -->|"resolved on first getIt&lt;AuthProvider&gt;()"| P["AuthProvider instance"]
    R2 -->|"resolved on first getIt&lt;SessionPort&gt;()"| S["SessionPort instance"]
```

The two registrations are the entire public contract the root `registerAuthDependencies` consumes — it asks `GetIt` for an `AuthProvider` and a `SessionPort` and never learns the concrete target type. The table below records what each registration binds, so the fourth adapter author can verify the pair is complete before moving on.

| Registration | Port contract | Concrete type | Shared dependencies |
| -- | -- | -- | -- |
| Provider | `AuthProvider` | `<Target>CredentialAuthProvider` | `wired` channel, resolved context, flavor |
| Store | `SessionPort` | `<Target>SessionStore` | `wired` channel, resolved context, flavor |

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L38-L51), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L46-L63)

## The Supporting Cast: Context, Exception, and the Recoverable-Code Set

Three small artifacts make the constructor and set steps type-check, and the fourth adapter author fills each with target-specific data rather than new logic. The **context** is an immutable value object of app-identity fields (Android uses `packageName` + `signatureHash`; iOS and macOS use `bundleId` + `teamId`) whose fields are merged into every channel request by the provider's `_contextArgs`. The **exception** is a three-field typed failure — `code`, `message`, `recoverable` — that the envelope's `onTyped` factory instantiates. The **recoverable-code set** is a `static const Set<String>` on the channel that the taxonomy hook reads to decide recoverability; it is pure data, and the mapper is a one-liner, `recoverable: recoverableCodes.contains(code)`.

| Artifact | Android | iOS | macOS | Fourth-adapter action |
| -- | -- | -- | -- | -- |
| Context fields | `packageName`, `signatureHash` | `bundleId`, `teamId` | `bundleId`, `teamId` | Declare the target's identity fields |
| Recoverable codes | `user_cancelled`, `api_unavailable`, `timeout` | `user_cancelled`, `biometry_lockout`, `timeout` | `user_cancelled`, `interaction_not_allowed`, `timeout` | Declare the target's recoverable native codes |
| Flavor knob | none | `IosKeychainPolicy` | `dataProtection` (bool) | Declare a flavor only if the platform needs one |

Sources: [android_auth_context.dart](packages/zuraffa_auth_android/lib/src/android_auth_context.dart#L1-L7), [ios_auth_context.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_context.dart#L1-L7), [ios_auth_exception.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_exception.dart#L1-L12), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L13-L41)

## The Recipe, Step by Step

The ordered procedure below is the full recipe; each step maps to a file in the anatomy and to a test group that proves it. The flow is linear because the dependency gradient forbids reordering — the channel cannot be written before its exception type exists, and the composition root cannot be written before the provider and store exist.

```mermaid
flowchart TD
    S1["1. Scaffold package<br/>pubspec: zuraffa, zuraffa_session,<br/>zuraffa_auth, zuraffa_auth_platform"] --> S2["2. Context value object"]
    S2 --> S3["3. Typed exception<br/>(code, message, recoverable)"]
    S3 --> S4["4. Channel<br/>recoverableCodes + PlatformAuthEnvelope delegation"]
    S4 --> S5["5. Provider<br/>implements AuthProvider"]
    S5 --> S6["6. Store<br/>implements SessionPort"]
    S6 --> S7["7. register.dart<br/>CONSTRUCTOR + SET"]
    S7 --> S8["8. Barrel export"]
    S8 --> S9["9. Scripted-channel tests<br/>U1-U10 + A1-A3"]
```

The scaffold step pins the same four in-family dependencies every adapter declares — `zuraffa`, `zuraffa_session`, `zuraffa_auth`, and `zuraffa_auth_platform` — with the platform core supplying the envelope and the app package supplying the port contracts. The provider step implements `signIn`, `refresh`, and a best-effort `signOut` that swallows every failure, centralizing request assembly in a private `_invoke` that rejects a `null` payload as a typed `empty_response`, and token mapping in `_tokenFrom`. The store step implements `save`, `load`, `list`, and `delete` under a service prefix, and its `load` must return `null` (never throw) on a corrupt payload to satisfy the `SessionPort` contract.

| Step | File | Key obligation | Proving test group |
| -- | -- | -- | -- |
| 1 | `pubspec.yaml` | Four in-family dependencies | package-hygiene group |
| 2 | `<target>_auth_context.dart` | Immutable identity fields | (exercised via provider) |
| 3 | `<target>_auth_exception.dart` | `(code, message, recoverable)` | U1/U2 |
| 4 | `<target>_auth_channel.dart` | `recoverableCodes` + envelope delegation | U1, U2, U3 |
| 5 | `<target>_credential_auth_provider.dart` | `AuthProvider`; best-effort `signOut` | U4, U5, U6 |
| 6 | `<target>_session_store.dart` | `SessionPort`; corrupt → `null` | U7, U8, U9 |
| 7 | `register.dart` | Constructor-plus-set | U10 |
| 8 | barrel | Re-export all six | (compile) |
| 9 | `test/` | Scripted channel + journeys | A1-A3 |

Sources: [pubspec.yaml](packages/zuraffa_auth_macos/pubspec.yaml#L10-L19), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L64-L113), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L37-L52), [tasks.md](specs/005-macos-auth-adapter/tasks.md#L11-L18)

## What the Recipe Replaces: Before and After

The recipe earns its keep by replacing an ad-hoc registration that wires the raw injected channel straight into the container. The naive form compiles and even works in a happy-path demo, but it silently drops the fail-closed guarantee and the timeout knob, and it lets the provider and store drift onto different channel instances. The recipe form closes both gaps for free.

| Concern | Naive registration (before) | Recipe registration (after) |
| -- | -- | -- |
| Missing channel | Null/late crash at first call | Typed `channel_not_wired`, non-recoverable |
| Injected timeout | Ignored | Applied via channel reconstruction |
| Channel identity | Provider and store may differ | One shared `wired` instance |
| Context default | Caller must supply | `const unknown` placeholder resolved |
| Flavor consistency | Per-call ad hoc | Threaded into both registrations |

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L23-L51), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L430-L451)

## Contract Checklist and Test Groups

Before declaring the fourth adapter done, the author verifies the recipe against the same ten functional-requirement groups and three acceptance journeys the shipped adapters use. The scripted channel — an in-memory fake that records call order and argument maps and replays responses, errors, and latencies — stands in for the native embedder, so the entire Dart half is testable without a device. The composition test additionally proves the lazy-singleton identity (`getIt<AuthProvider>()` returns the same instance twice) and that an injected timeout surfaces as a recoverable `timeout` end to end.

| Group | Requirement under test | What it proves about the recipe |
| -- | -- | -- |
| U1 | Envelope decodes success payloads | Channel delegates to `PlatformAuthEnvelope` |
| U2 | Error taxonomy | `recoverableCodes` + `no_credentials` mapping |
| U3 | Timeout window | Constructor's timeout branch is functional |
| U4-U6 | `signIn` / `refresh` / best-effort `signOut` | Provider honors the `AuthProvider` contract |
| U7-U9 | Store round-trip, flavor flags, `SessionPort` compliance | Store honors the `SessionPort` contract |
| U10 | Composition root | Set step registers both ports; lazy identity; timeout honored |
| A1-A3 | Authorize → persist → restore; typed errors; restart | End-to-end through the real `AuthService` |

Sources: [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L20-L35), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L416-L485), [tasks.md](specs/005-macos-auth-adapter/tasks.md#L11-L18)

## Troubleshooting the Recipe

When a fourth adapter misbehaves, the cause is almost always a skipped recipe step rather than a subtle bug. The table below maps the common symptoms to their recipe-level root cause and the fix, so the author can diagnose without re-deriving the whole pattern.

| Symptom | Root cause (recipe step skipped) | Fix |
| -- | -- | -- |
| `channel_not_wired` at first call | Constructor step passed no channel | Inject a channel, or accept the fail-closed default until the embedder lands |
| Injected `timeout` has no effect | Constructor step used the channel as-is | Reconstruct with `(invoke: channel.invoke, timeout: timeout)` |
| `getIt<AuthProvider>()` throws "not registered" | Set step registered only the store | Register both `AuthProvider` and `SessionPort` |
| Provider and store use different channels | Set step built two channels | Share the single `wired` instance across both registrations |
| Corrupt session crashes `restore` | Store `load` rethrew the parse error | Catch and return `null` (SessionPort contract) |
| Unknown native code loses its code | Channel re-coded the failure | Preserve verbatim; only `recoverableCodes` decides the flag |
| Sign-out throws | Provider `signOut` did not swallow | Wrap the `revoke` call in `try/catch (_) {}` |

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L26-L51), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L43-L52), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L64-L74), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107)

## Where to Go Next

Having extracted the constructor-plus-set recipe, apply it against the concrete references it generalizes. Read the shared machinery the channel delegates to in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and the pure data tables that feed the taxonomy hook in [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables). Study the three worked examples the recipe was distilled from — [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store), [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy), and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain) — then confirm the lazy-singleton contract the set step relies on in [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract). To verify the finished adapter, run the offline gate in [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) and the test strategy in [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).