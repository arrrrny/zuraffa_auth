`packages/zuraffa_auth_ios` is the iOS member of the federated adapter family: a **pure-Dart** package that satisfies the root `AuthProvider` and `SessionPort` contracts while knowing nothing about Swift, Objective-C, or the Security framework. Everything platform-specific — Sign in with Apple-shaped authorization, Keychain accessibility classes, the iOS error vocabulary — is expressed as a documented method/error protocol spoken over a single injected channel seam, which makes the entire Dart half testable against a scripted fake and leaves the native embedder as a host responsibility rather than a dependency. This page dissects that design: the channel and its taxonomy, the provider's payload discipline, the accessibility policy and its write-boundary validation, the store's `SessionPort` compliance, and the composition root that wires it all together.

Sources: [spec.md](specs/004-ios-auth-adapter/spec.md#L13-L20), [README.md](packages/zuraffa_auth_ios/README.md#L1-L8)

## Architectural Position: One Seam, Two Contracts

The package is seven source files behind one barrel, and its dependency graph is the whole architectural statement: `zuraffa_auth` for the port contracts, `zuraffa_auth_platform` for the shared envelope, `zuraffa_session` for `PortableSession`/`SessionPort`, and `zuraffa` for `GetIt` — with no Flutter and no platform-channel plugin anywhere in the graph. Before reading the diagram, note the two directions of dependency: the host app depends on the *interfaces* (`AuthProvider`, `SessionPort`), the root `AuthService` consumes those same interfaces, and the concrete iOS classes are registered under them — which is precisely what makes the adapter swappable for a sibling or a test double.

Sources: [pubspec.yaml](packages/zuraffa_auth_ios/pubspec.yaml#L10-L14), [zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L1-L12)

```mermaid
flowchart TB
    APP["Host app"] --> AS["AuthService (root package)"]
    AS -->|AuthProvider| P["IosCredentialAuthProvider"]
    AS -->|SessionPort| S["IosKeychainSessionStore"]
    P --> C["IosAuthChannel"]
    S --> C
    C --> E["PlatformAuthEnvelope<br/>decode · timeout · typed errors"]
    E -->|"ChannelInvoke"| N["Native embedder<br/>(out of scope)"]
    N -.->|"authorize / refreshCredential / revokeCredential"| APL["Sign in with Apple"]
    N -.->|"secureWrite / secureRead / secureKeys / secureDelete"| KC["Keychain"]
    R["registerIosAuthDependencies"] -.->|"registerLazySingleton"| AS
    R -.-> C
```

The barrel exports every public surface — channel, context, exception, provider, policy, store, and the register function — so a host imports one library and gets the full adapter. The spec's own project-structure section pins this seven-file layout as the intended shape, and the plan records the one iOS-specific risk the design had to absorb: policy validation must fail at the *write* boundary, not at construction.

Sources: [zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L5-L11), [plan.md](specs/004-ios-auth-adapter/plan.md#L27-L47)

| File | Role | Notable surface |
| -- | -- | -- |
| `ios_auth_channel.dart` | The seam | `recoverableCodes`, `call`, 30 s default window |
| `ios_credential_auth_provider.dart` | `AuthProvider` | `authorize` / `refreshCredential` / `revokeCredential` |
| `ios_keychain_session_store.dart` | `SessionPort` | `secureWrite` / `secureRead` / `secureKeys` / `secureDelete` |
| `ios_keychain_policy.dart` | Value object | `whenUnlocked` / `afterFirstUnlock` / `always` / `custom` |
| `ios_auth_context.dart` | Value object | `bundleId`, `teamId` merged into every request |
| `ios_auth_exception.dart` | Typed failure | `code`, `message`, `recoverable` |
| `register.dart` | Composition root | Timeout knob, policy default, unwired sentinel |

Sources: [plan.md](specs/004-ios-auth-adapter/plan.md#L29-L41)

## The Channel: Envelope Reuse and the iOS Taxonomy as a Const Set

`IosAuthChannel` is 42 lines long and contains exactly one decision: which native codes are recoverable. It owns no transport logic, no decoding, and no timeout machinery — `call` simply constructs a `PlatformAuthEnvelope` with the injected `invoke`, the configured `timeout`, `IosAuthException.new` as the typed-exception factory, and a static `_mapNativeError` hook. The recoverable set is a `const` of three codes (`user_cancelled`, `biometry_lockout`, `timeout`); everything else — including `keychain_unavailable` and any unknown code — is non-recoverable and preserved verbatim. The shared envelope mechanics themselves (payload decoding, the timeout window, the typed-error plumbing) are documented once in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing); this page only records what iOS contributes on top.

Sources: [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L9-L41), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L56)

The error surface an iOS host must handle is the union of four producers, and the ordering between them is enforced in the shared core rather than in the adapter. The core's `_typedError` evaluates the `no_credentials` → `AuthException('invalid_credentials', …)` normalization *before* consulting the adapter's `mapNativeError`, so a native "no credentials" report never reaches the iOS taxonomy at all; a thrown non-`AuthException` transport failure is wrapped as `channel_error`; and the provider and store contribute their own local codes (`empty_response`, `malformed_response`, `invalid_policy`).

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L107), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L10-L17)

| Origin | Code | Type | Recoverable |
| -- | -- | -- | -- |
| Core mapping (pre-taxonomy) | `no_credentials` | `AuthException` | — (normalized to `invalid_credentials`) |
| Envelope | `timeout` | `IosAuthException` | yes |
| Envelope | `channel_error` | `IosAuthException` | no |
| Envelope | `malformed_response` | `IosAuthException` | no |
| iOS taxonomy | `user_cancelled`, `biometry_lockout` | `IosAuthException` | yes |
| iOS taxonomy | `keychain_unavailable`, unknown codes | `IosAuthException` | no |
| Provider | `empty_response`, `malformed_response` | `IosAuthException` | no |
| Store | `invalid_policy` | `IosAuthException` | no |

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L65-L107), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L36-L42), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L78-L89)

Two taxonomy decisions deserve emphasis because they are policy, not accident. First, the envelope's own timeout and a *native* `timeout` code are deliberately the same failure class from the app's point of view — both surface as a recoverable `timeout`, so hosts need only one retry path. Second, unknown codes are never re-coded: the adapter's mapper returns a failure carrying the native string verbatim, which keeps forward compatibility when a future iOS version reports a code this package has never heard of. The full cross-adapter comparison lives in [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables).

Sources: [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L35-L40), [spec.md](specs/004-ios-auth-adapter/spec.md#L124-L126)

## The Apple-Authorization Provider: Method Mapping and Payload Discipline

`IosCredentialAuthProvider` declares `id = 'ios-authorization'` and `kind = AuthProviderKind.biometric`, and implements the three port methods as thin, strictly-validated translations over the channel. The `biometric` classification is a taxonomy decision rather than a claim about the mechanism: the port's `AuthProviderKind` enum offers only `password`, `oauth`, `apiKey`, `anonymous`, and `biometric`, and device-backed platform authorization is the nearest fit — the enum has no dedicated "platform" member. The port contract itself (`AuthCredentials`, `AuthResult`, and the never-throw `signOut`) is documented in [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures).

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L10-L25), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L4-L4)

| Method | Request args | Mapped result | Rejection path |
| -- | -- | -- | -- |
| `authorize` | `identifier`, `secret`, `…extras`, `bundleId`, `teamId` | `AuthResult(token, subject, displayName?, email?)` | missing `subject` → `malformed_response` |
| `refreshCredential` | token fields + context | `AuthToken` | missing `accessToken` → `malformed_response` |
| `revokeCredential` | `accessToken` + context | — (any) | swallowed entirely |

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L27-L71), [README.md](packages/zuraffa_auth_ios/README.md#L30-L34)

Two argument-precedence details are worth internalizing before writing a host, because both are consequences of spread order rather than explicit policy. Inside the `signIn` literal, `...credentials.extras` is spread **after** `identifier` and `secret`, so an extra keyed `identifier` shadows the real identifier on the wire. By contrast, `_invoke` spreads `_contextArgs` **last**, so `bundleId` and `teamId` are unshadowable — the app identity metadata always wins. The same `_contextArgs` map is merged into all three methods, which is why the context object is described as "merged into every channel request."

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L29-L33), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L73-L91), [ios_auth_context.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_context.dart#L1-L8)

Payload validation is deliberately narrow: exactly two fields are mandatory — `subject` on sign-in and `accessToken` on both token-producing calls — and `tokenType` defaults to `'Bearer'` when absent, while `refreshToken`, `expiresAt`, `scope`, `displayName`, and `email` pass through as nullable. A `null` payload from the platform is a distinct typed failure (`empty_response`, non-recoverable) raised by `_invoke` before any mapping begins. `signOut` is best-effort by construction: the `revokeCredential` call sits inside a bare `try`/`catch (_) {}`, so every failure — typed or transport — is swallowed and sign-out never throws, exactly as the port promises.

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L36-L48), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L61-L71), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L93-L109)

## The Keychain Accessibility Policy: Declared, Validated at the Write Boundary

`IosKeychainPolicy` is a four-constructor value object over a single `String`: three canonical constants (`whenUnlocked`, `afterFirstUnlock`, `always`) plus an escape hatch, `custom(value)`, for hosts that need a policy string this package does not know. The store holds one policy per instance and attaches it to **every write** as the `accessibility` argument of `secureWrite` — the policy is not a global setting but a property of the store instance, which is what allows different stores (and therefore different sessions) to declare different accessibility in the same app.

Sources: [ios_keychain_policy.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_policy.dart#L1-L11), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L22-L38)

| Policy value | Constant | Store default? | Notes |
| -- | -- | -- | -- |
| `whenUnlocked` | `IosKeychainPolicy.whenUnlocked` | no | Strictest of the three canonical values |
| `afterFirstUnlock` | `IosKeychainPolicy.afterFirstUnlock` | yes | Constructor and composition-root default |
| `always` | `IosKeychainPolicy.always` | no | Declared for completeness; modern hosts are expected to declare `afterFirstUnlock` |
| anything else | `IosKeychainPolicy.custom(v)` | no | Typed non-recoverable `invalid_policy` at first write |

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L16-L28), [spec.md](specs/004-ios-auth-adapter/spec.md#L120-L121)

Validation timing is the sharpest design constraint in the package: `_requireKnownPolicy()` runs at the top of `save`, **not** in the constructor, so a store may be built with any policy and only the first write refuses it — and it refuses *before* the transport is touched. The sequence below shows the full write path; the note on the self-call is the contract FR-008 pins, and the suite asserts it by checking the scripted channel recorded zero calls when the policy is unknown.

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L30-L38), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L78-L89), [plan.md](specs/004-ios-auth-adapter/plan.md#L43-L47)

```mermaid
sequenceDiagram
    participant App
    participant Store as IosKeychainSessionStore
    participant Ch as IosAuthChannel
    participant Host as Native embedder
    App->>Store: save(session)
    Store->>Store: _requireKnownPolicy()
    Note over Store: unknown value → invalid_policy<br/>thrown BEFORE transport
    Store->>Ch: secureWrite{key, value: JSON, accessibility}
    Ch->>Host: invoke(...)
    Host-->>App: {written: true} / typed error
    App->>Store: load(id)
    Store->>Ch: secureRead{key}
    Ch-->>Store: {value: String?}
    Note over Store: non-String or bad JSON → null (signed-out)
```

The rationale is a separation of construction from use: a composition root can register a store with a policy placeholder without risking a throw at startup, and a misconfiguration surfaces at the first real persistence attempt with a typed, non-recoverable code that names the known values. The deliberate-mutant sweep confirms this is load-bearing — removing `_requireKnownPolicy()` from `save` was caught by the targeted test, and the mutant was killed.

Sources: [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L339-L357), [mutant-run.md](specs/004-ios-auth-adapter/tdd/mutant-run.md#L7-L11)

## The Session Store and SessionPort Compliance

`IosKeychainSessionStore` persists a `PortableSession` as its JSON envelope under the `zuraffa-auth.session.` service prefix: `save` JSON-encodes `session.toJson()` and writes it through `secureWrite` with the key `'zuraffa-auth.session.<id>'` and the declared `accessibility`; `load` reads through `secureRead` and returns `null` for a missing value, a non-`String` value, or a JSON decode failure. That last clause is the `SessionPort` contract in action — a corrupted payload reads as signed-out and never crashes — and the same discipline extends to `list`, which enumerates keys via `secureKeys`, skips foreign prefixes and unreadable entries, and returns only the sessions that survived, and to `delete`, which reports whether a session was actually removed by checking the `deleted` flag in the response.

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L14-L76), [spec.md](specs/004-ios-auth-adapter/spec.md#L73-L77)

The store's behavior is verified against the real `AuthService`, not just in isolation: acceptance journey A1 drives authorize → persist → restore through the root service over one scripted channel, and A3 proves restart survival by building a *second* service over the same backing store while the native `authorize` now reports `no_credentials` — the session is restored from the Keychain envelope alone. How the root service consumes `SessionPort` and the `authJson` storage entry is covered in [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry).

Sources: [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L454-L482), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L512-L560)

## The Composition Root: Constructor-Plus-Set and the Timeout Knob

`registerIosAuthDependencies` takes four optional knobs — `channel`, `context`, `timeout`, `policy` — and resolves them in a fixed order. With no channel it installs an **unwired sentinel**: an `IosAuthChannel` whose `invoke` throws `IosAuthException('channel_not_wired', …, recoverable: false)`, so a forgotten injection fails typed at first use rather than at registration. An injected `timeout` rebuilds the channel around the same `invoke` with the new window; an omitted `policy` defaults to `afterFirstUnlock`; and an omitted `context` defaults to `bundleId`/`teamId` of `'unknown'`. Both subjects are then registered as lazy singletons under the exact interfaces the root composition root consumes — `AuthProvider` and `SessionPort` — which is the family-wide registration contract.

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L49), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L18-L22)

| Knob | Default | Effect |
| -- | -- | -- |
| `channel` | unwired sentinel | Transport seam; absence fails typed on first use |
| `context` | `bundleId`/`teamId` = `'unknown'` | Merged last into every request; unshadowable |
| `timeout` | channel's own (30 s) | Rebuilds the channel with the injected window |
| `policy` | `afterFirstUnlock` | Attached to every `secureWrite`; validated at first write |

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L24-L48), [spec.md](specs/004-ios-auth-adapter/spec.md#L78-L82)

One behavioral consequence of the sentinel is invisible in the register file and only emerges from the envelope's catch order: the sentinel throws `IosAuthException`, which implements `Exception` directly and is **not** an `AuthException`, so the envelope's generic `catch` re-wraps it as a non-recoverable `channel_error` — the `channel_not_wired` code survives only inside the message text. The end-to-end timeout test (U10) proves the knob is functional from day one, a lesson the plan records as applied by design from the Android adapter's review. The lazy-singleton contract itself is documented in [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract), and the constructor-plus-set recipe is generalized in [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](18-adding-a-fourth-adapter-the-constructor-plus-set-recipe).

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L24-L35), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L71-L79), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L416-L452), [plan.md](specs/004-ios-auth-adapter/plan.md#L7-L11)

## The Host Protocol: What the Native Embedder Must Speak

Because the native half is a contract rather than a dependency, the README's method table *is* the embedder's specification: seven methods, their argument shapes, their result shapes, and the error envelope `{'error': {'code', 'message'}}` — or a thrown transport failure, which the envelope normalizes to `channel_error`. A host implements these natively (Sign in with Apple plus Keychain services handlers) and injects the `invoke` function; the Dart package never imports a plugin.

Sources: [README.md](packages/zuraffa_auth_ios/README.md#L28-L44), [spec.md](specs/004-ios-auth-adapter/spec.md#L117-L119)

| Method | Args | Result | Errors |
| -- | -- | -- | -- |
| `authorize` | `identifier`, `secret`, extras, `bundleId`, `teamId` | token payload + `subject`, `displayName?`, `email?` | typed |
| `refreshCredential` | token fields + context | token payload | typed |
| `revokeCredential` | `accessToken` + context | any (best-effort) | swallowed |
| `secureWrite` | `key`, `value` (JSON), `accessibility` | any | typed |
| `secureRead` | `key` | `{value: String?}` | typed |
| `secureKeys` | `prefix` | `{keys: [String]}` | typed |
| `secureDelete` | `key` | `{deleted: bool}` | typed |

Sources: [README.md](packages/zuraffa_auth_ios/README.md#L30-L38)

## What the Suite Actually Proves

Verification is correspondingly seam-based: 26 executed test cases (25 declarations, one of which is looped over two native codes) drive every subject through one scripted fake channel, covering 22 declared behaviors — 3 acceptance, 10 unit, 9 contract — with a 3/3 deliberate-mutant kill rate and `dart analyze` clean. The acceptance journeys are the meaningful ones: authorize → typed result → persist with the declared policy → restore after restart, all through the *real* root `AuthService` rather than a mock of it.

Sources: [verification.md](specs/004-ios-auth-adapter/tdd/verification.md#L13-L35), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L125-L142), [mutant-run.md](specs/004-ios-auth-adapter/tdd/mutant-run.md#L7-L14)

| Group | Proves | Key assertion |
| -- | -- | -- |
| U1–U3 | Envelope, taxonomy, timeout | Unknown code preserved verbatim; 30 s default window |
| U4–U6 | Provider mapping | `bundleId`/`teamId` in args; revoke failures swallowed |
| U7–U8 | Store + policy | `accessibility` on the write; `invalid_policy` refused before transport |
| U9 | `SessionPort` compliance | Corrupt payload → `null`; foreign keys skipped |
| U10 | Composition | Same instance per registration; injected timeout honored end to end |
| A1–A3 | Journeys | Persist → restore → restart survival through `AuthService` |

Sources: [test-list.md](specs/004-ios-auth-adapter/tdd/test-list.md#L12-L16), [test-list.md](specs/004-ios-auth-adapter/tdd/test-list.md#L31-L42), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L562-L596)

The suite also carries a package-hygiene group that asserts the publish graph structurally — in-family constraints track the app and platform-core versions, and the dev-time `path: ../zuraffa_auth` override is expected in the working copy — which is the adapter-level expression of the mono-version discipline. The broader testing philosophy (scripted seams, in-memory doubles, mutation testing) is documented in [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing), and the TDD artifacts behind these numbers in [The TDD Extension Lifecycle: Test Lists, Cycle Logs, and Verification Records](26-the-tdd-extension-lifecycle-test-lists-cycle-logs-and-verification-records).

Sources: [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L562-L596), [verification.md](specs/004-ios-auth-adapter/tdd/verification.md#L1-L19)

## Reading Order

Continue with [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain) for the sibling that swaps the accessibility string for a data-protection flavor plus partition scoping, or [Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store) for the Credential-Manager counterpart. To see how the iOS provider's `AuthResult` and the store's envelopes flow through the root service, read [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out); for the family-wide selection matrix, see [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix).