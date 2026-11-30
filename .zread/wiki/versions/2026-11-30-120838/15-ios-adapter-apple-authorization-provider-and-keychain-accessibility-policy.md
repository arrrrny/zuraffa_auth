`packages/zuraffa_auth_ios` is the iOS member of the federated adapter family: a **pure-Dart** package that satisfies the root `AuthProvider` and `SessionPort` contracts while knowing nothing about Swift, Objective-C, or the Security framework. Everything platform-specific — Sign in with Apple-shaped authorization, Keychain item storage, and the accessibility class attached to every write — is expressed as a *documented method/error protocol* spoken over a single injected `ChannelInvoke` seam. This page dissects that adapter from the outside in: the seam and its taxonomy, the provider's payload discipline, the store's accessibility policy and its write-boundary validation, and the composition root that ties them together. The native embedder that ultimately calls `ASAuthorizationController` and `SecItemAdd` is deliberately out of scope, so what follows is a precise account of the Dart half and the contract it demands from its host.

Sources: [spec.md](specs/004-ios-auth-adapter/spec.md#L13-L20), [README.md](packages/zuraffa_auth_ios/README.md#L1-L8)

## Architectural Position: One Seam, Two Contracts

The package is seven source files and one barrel, and its dependency graph is the whole architectural statement: `zuraffa_auth` for the port contracts, `zuraffa_auth_platform` for the shared envelope, `zuraffa_session` for `PortableSession`/`SessionPort`, and `zuraffa` for `GetIt`. There is no Flutter dependency, no plugin registration, and no platform channel type — the transport is a `typedef` the host supplies.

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

The two contracts are registered under the *same* interfaces the root composition root consumes, which is what makes the adapter swappable: `IosCredentialAuthProvider` is registered as `AuthProvider` and `IosKeychainSessionStore` as `SessionPort`, both as lazy singletons over one wired channel instance. The file layout mirrors the Android and macOS siblings one-for-one — channel, context, exception, provider, store, register — so the family reads as a single template with per-platform substitutions rather than three independent designs.

Sources: [pubspec.yaml](packages/zuraffa_auth_ios/pubspec.yaml#L10-L14), [zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L1-L12), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L36-L48)

| File | Role | Notable surface |
| -- | -- | -- |
| `ios_auth_channel.dart` | The seam | `recoverableCodes`, `call`, 30 s default window |
| `ios_credential_auth_provider.dart` | `AuthProvider` | `authorize` / `refreshCredential` / `revokeCredential` |
| `ios_keychain_session_store.dart` | `SessionPort` | `secureWrite` / `secureRead` / `secureKeys` / `secureDelete` |
| `ios_keychain_policy.dart` | Value object | `whenUnlocked` / `afterFirstUnlock` / `always` / `custom` |
| `ios_auth_context.dart` | Value object | `bundleId`, `teamId` merged into every request |
| `ios_auth_exception.dart` | Typed failure | `code`, `message`, `recoverable` |
| `register.dart` | Composition root | Timeout knob, policy default, unwired sentinel |

Sources: [plan.md](specs/004-ios-auth-adapter/plan.md#L27-L41)

## The Channel: Envelope Reuse, Taxonomy as a Const Set

`IosAuthChannel` is 42 lines long and contains exactly one decision: which native codes are recoverable. It owns no transport logic, no decoding, and no timeout machinery — `call` constructs a `PlatformAuthEnvelope` with the injected `invoke`, the configured `timeout`, `IosAuthException.new` as the exception factory, and `_mapNativeError` as the taxonomy hook, then delegates. The recoverable set is `user_cancelled`, `biometry_lockout`, and `timeout`; everything else, including `keychain_unavailable` and any code the native side invents later, is non-recoverable and **preserved verbatim** rather than re-coded. That last property is the adapter's forward-compatibility guarantee: a new native failure degrades to a non-recoverable typed error carrying its own code, never to a generic crash.

Sources: [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L9-L41), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L56)

| Origin | Code | Type | Recoverable |
| -- | -- | -- | -- |
| Core mapping (pre-taxonomy) | `no_credentials` | `AuthException` | — (mapped to `invalid_credentials`) |
| Envelope | `timeout` | `IosAuthException` | ✅ |
| Envelope | `channel_error` | `IosAuthException` | ❌ |
| Envelope | `malformed_response` | `IosAuthException` | ❌ |
| iOS taxonomy | `user_cancelled`, `biometry_lockout` | `IosAuthException` | ✅ |
| iOS taxonomy | `keychain_unavailable`, unknown | `IosAuthException` | ❌ |
| Provider | `empty_response`, `malformed_response` | `IosAuthException` | ❌ |
| Store | `invalid_policy` | `IosAuthException` | ❌ |

The ordering matters and is enforced in the shared core, not in the adapter: `_typedError` evaluates the `no_credentials` → `AuthException('invalid_credentials', …)` mapping *before* consulting `mapNativeError`, so a native "no credentials" report is normalized into the core's own typed failure while the original message survives. The iOS-specific taxonomy therefore only ever sees codes the core has not already claimed. Full decode/timeout mechanics belong to [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing); the family-wide taxonomy-as-data pattern is dissected in [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables).

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L10-L17)

## Apple Authorization Provider: Method Mapping and Payload Discipline

`IosCredentialAuthProvider` declares `id = 'ios-authorization'` and `kind = AuthProviderKind.biometric`, and implements the three port methods as thin, strictly-validated translations. `signIn` invokes `authorize` with the credential pair, the caller's `extras`, and the `IosAuthContext` metadata; `refresh` invokes `refreshCredential` with the five `AuthToken` fields; `signOut` invokes `revokeCredential` inside a bare `catch (_) {}` so that no failure — typed or transport — can escape. Because `signOut` deliberately bypasses the `_invoke` helper, it also skips the `empty_response` check: a `null` revocation payload is a success, which is precisely what "best-effort" means at this boundary.

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L10-L71)

| Method | Request args | Mapped result | Rejection path |
| -- | -- | -- | -- |
| `authorize` | `identifier`, `secret`, `…extras`, `bundleId`, `teamId` | `AuthResult(token, subject, displayName?, email?)` | missing `subject` → `malformed_response` |
| `refreshCredential` | `accessToken`, `refreshToken`, `tokenType`, `expiresAt`, `scope` + context | `AuthToken` | missing `accessToken` → `malformed_response` |
| `revokeCredential` | `accessToken` + context | — | swallowed entirely |

Two argument-precedence details are worth internalizing before writing a host, because both are consequences of spread order rather than explicit policy. Inside the `signIn` literal, `...credentials.extras` is spread **after** `identifier` and `secret`, so an extra keyed `identifier` shadows the real identifier; inside `_invoke`, `..._contextArgs` is spread **last**, so `bundleId` and `teamId` are unshadowable — a caller cannot spoof app identity through `extras`. The mutant sweep for this adapter specifically re-injected the removal of that context merge and confirmed the suite kills it, which is the regression guard for the precedence contract.

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L27-L33), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L73-L91), [mutant-run.md](specs/004-ios-auth-adapter/tdd/mutant-run.md#L7-L11)

Payload validation is deliberately narrow: exactly two fields are mandatory (`subject` on sign-in, `accessToken` on both token-producing calls) and `tokenType` defaults to `'Bearer'` when absent. Everything else is passed through as nullable. The `kind = biometric` declaration is a taxonomy decision with a downstream consequence — `AuthService` stamps `provider.kind` into the persisted `AuthIdentity`, so a restored iOS session reports `biometric` rather than `oauth`, and any consumer branching on kind (UI copy, policy gates) sees the platform-authorization flow as biometric. The port itself is specified in [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures); the lifecycle that consumes these methods is in [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out).

Sources: [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L93-L109), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L4-L4), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L112-L126)

## Keychain Session Store and the Accessibility Policy

`IosKeychainPolicy` is a four-constructor value object over a single `String`: three canonical constants (`whenUnlocked`, `afterFirstUnlock`, `always`) plus an escape hatch `custom(value)`. The store holds one policy per instance and attaches it to **every write** as the `accessibility` argument of `secureWrite`; reads, key enumeration, and deletion carry no policy, which mirrors the platform model where accessibility is an item attribute fixed at creation time. The default in both the store constructor and the composition root is `afterFirstUnlock`.

Sources: [ios_keychain_policy.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_policy.dart#L1-L11), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L22-L38)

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

Validation timing is the sharpest design constraint in the package: `_requireKnownPolicy()` runs at the top of `save`, *not* in the constructor, so a store may be built with any policy and only the first write refuses it — and it refuses **before** the transport is touched. The suite pins exactly that ordering by asserting the scripted channel's call log is empty after the throw. Note also that validation is **value-based, not constructor-based**: `IosKeychainPolicy.custom('whenUnlocked')` passes because `knownPolicies` contains the string, while `custom('forever')` fails; the named constructors are sugar, and the invariant lives in the value.

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L78-L89), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L339-L357), [plan.md](specs/004-ios-auth-adapter/plan.md#L43-L47)

| Policy value | Constant | Store default? | Notes |
| -- | -- | -- | -- |
| `whenUnlocked` | `IosKeychainPolicy.whenUnlocked` | ❌ | Strictest of the three canonical values |
| `afterFirstUnlock` | `IosKeychainPolicy.afterFirstUnlock` | ✅ | Composition-root and constructor default |
| `always` | `IosKeychainPolicy.always` | ❌ | Declared for completeness; hosts on modern iOS are expected to declare `afterFirstUnlock` |
| anything else | `IosKeychainPolicy.custom(v)` | ❌ | Typed non-recoverable `invalid_policy` at first write |

Persistence semantics follow the `SessionPort` contract to the letter. Keys are namespaced under the `zuraffa-auth.session.` service prefix; `save` JSON-encodes the `PortableSession` envelope; `load` returns `null` for a missing value, a non-`String` value, or a JSON decode failure, so **corruption reads as signed-out and never throws**; `list` enumerates via `secureKeys`, re-filters the prefix client-side as defense in depth, and skips unreadable entries while keeping the rest; `delete` returns `payload?['deleted'] == true`, so a `null` payload reports `false`. One structural cost is visible in `list`: it issues one `secureRead` per enumerated key, making enumeration O(n) round trips over the seam — acceptable for the single-namespace v1 scope, but the place to look first if a host ever needs multi-account enumeration. The persistence layer beneath `PortableSession` is covered in [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry).

Sources: [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L14-L76), [spec.md](specs/004-ios-auth-adapter/spec.md#L115-L123)

## Composition Root: Constructor-Plus-Set and the Timeout Knob

`registerIosAuthDependencies` takes four optional knobs — `channel`, `context`, `timeout`, `policy` — and resolves them in a fixed order. With no channel it installs an **unwired sentinel**: an `IosAuthChannel` whose `invoke` throws `IosAuthException('channel_not_wired', …, recoverable: false)`. With a channel and no timeout it uses the channel as-is; with both it rebuilds `IosAuthChannel(invoke: channel.invoke, timeout: timeout)`, preserving the transport seam (and therefore any scripted call log) while replacing the window. The provider receives `context ?? IosAuthContext(bundleId: 'unknown', teamId: 'unknown')`, and the store receives `policy ?? IosKeychainPolicy.afterFirstUnlock()`. Both registrations are lazy singletons, so `getIt<AuthProvider>()` twice returns the identical instance.

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L17-L49)

One behavioral consequence of this construction deserves explicit documentation, because it is invisible in the register file and only emerges from the envelope's catch order. The sentinel throws `IosAuthException`, which implements `Exception` directly and is **not** an `AuthException`; the envelope rethrows only `AuthException` and converts everything else to `channel_error`. An app that forgets to inject a channel therefore observes code `channel_error` (non-recoverable) with the `channel_not_wired` diagnostic preserved inside the message text — not the sentinel's own code. This differs from the Firebase adapter, whose unwired default *is* the gateway and thus bypasses the envelope entirely, and it is currently unpinned by any test in the iOS suite: the composition group asserts registration and timeout propagation but never exercises the unwired path.

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L24-L35), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L71-L79), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L416-L452)

| Knob | Default | Effect |
| -- | -- | -- |
| `channel` | unwired sentinel | Transport seam; absence fails typed on first use |
| `context` | `bundleId`/`teamId` = `'unknown'` | Merged last into every request; unshadowable |
| `timeout` | channel's own (30 s) | Rebuilds the channel with the injected window |
| `policy` | `afterFirstUnlock` | Attached to every `secureWrite`; validated at first write |

The recipe itself — constructor injection plus a register function, no mixins, no inheritance — is the family's fourth-adapter template, documented in [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe); the lazy-singleton contract it relies on is in [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract).

Sources: [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L36-L48), [android register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L16-L45)

## The Host Protocol and What the Suite Actually Proves

Because the native half is a contract rather than a dependency, the README's method table *is* the embedder's specification: seven methods, their argument shapes, their result shapes, and the error envelope `{'error': {'code', 'message'}}` (or a thrown transport failure, normalized to `channel_error`). A host implements `ChannelInvoke` against Apple's authorization services and the Keychain, and maps `SecItemAdd`/`SecItemCopyMatching` failures onto the documented codes — `keychain_unavailable` for an inaccessible keychain, `user_cancelled` for a dismissed sheet, `biometry_lockout` for a biometric lockout, `no_credentials` for an empty account store.

Sources: [README.md](packages/zuraffa_auth_ios/README.md#L28-L51), [spec.md](specs/004-ios-auth-adapter/spec.md#L117-L119)

Verification is correspondingly seam-based: 26 tests drive every subject through one scripted fake channel, covering 22 declared behaviors (3 acceptance, 10 unit, 9 contract) with a 3/3 deliberate-mutant kill rate and `dart analyze` clean. The acceptance journeys are the meaningful ones — authorize → typed `AuthResult` → policy-carrying `secureWrite` → restore through the **real** root `AuthService`, typed `user_cancelled` surfacing end to end, and restart survival via a second service over the same scripted store. The audit records `real_device: not applicable by design`, which is the honest boundary of the whole package: the typed contracts are proven, the Apple and Keychain behavior is asserted only against the documented protocol.

Sources: [verification.md](specs/004-ios-auth-adapter/tdd/verification.md#L13-L19), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L454-L560), [mutant-run.md](specs/004-ios-auth-adapter/tdd/mutant-run.md#L7-L14)

| Group | Proves | Key assertion |
| -- | -- | -- |
| U1–U3 | Envelope, taxonomy, timeout | Unknown code preserved verbatim; 30 s default |
| U4–U6 | Provider mapping | `bundleId`/`teamId` in args; revoke failures swallowed |
| U7–U8 | Store + policy | `accessibility` on the write; `invalid_policy` before transport |
| U9 | `SessionPort` compliance | Corrupt payload → `null`; foreign keys skipped |
| U10 | Composition | Same instance per registration; injected timeout honored |
| A1–A3 | Journeys | Persist → restore → restart survival through `AuthService` |

Sources: [test-list.md](specs/004-ios-auth-adapter/tdd/test-list.md#L8-L16), [test/ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L562-L596)

## Reading Order

Continue with [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain) for the sibling that swaps the accessibility string for a data-protection flavor plus partition scoping, or [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store) for the Credential Manager variant. For the machinery this page deliberately deferred, read [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables). To write a fourth adapter, the template is [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe); for the discipline that produced the evidence above, see [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).