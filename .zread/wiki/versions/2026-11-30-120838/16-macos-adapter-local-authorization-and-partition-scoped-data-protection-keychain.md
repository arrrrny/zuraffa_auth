The `zuraffa_auth_macos` package completes the platform adapter layer for desktop macOS by pairing a **LocalAuthentication-shaped credential provider** with a **partition-scoped data-protection Keychain session store** over a single injected transport seam. Unlike mobile adapters that rely on platform SDK plugins, `zuraffa_auth_macos` is implemented as a **pure Dart package** (`sdk: ^3.11.0`), decoupling the application-facing `AuthProvider` and `SessionPort` contracts from the native embedder while enforcing explicit cryptographic storage flavoring, per-application keychain access partitioning, and strict protocol validation at the Dart boundary. This page dissects the internal architecture, request/response envelopes, error routing rules, and dependency injection wiring of the macOS adapter for advanced developers integrating or extending native macOS authentication.

Sources: [pubspec.yaml](packages/zuraffa_auth_macos/pubspec.yaml#L1-L19), [zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L1-L11)

## Architectural Topology and Component Responsibilities

At first principles, the macOS adapter separates four orthogonal concerns: **application identity metadata** (`MacosAuthContext`), **typed failure representation** (`MacosAuthException`), **protocol transport and error normalization** (`MacosAuthChannel` built on `PlatformAuthEnvelope`), and the two domain ports (`MacosCredentialAuthProvider` implementing `AuthProvider` and `MacosKeychainSessionStore` implementing `SessionPort`). Before examining the call flows, consider the structural relationship between these components and the composition root `registerMacosAuthDependencies`, which binds a single wired channel instance and shared context configuration into both service ports.

```mermaid
graph TD
    subgraph CompositionRoot["Composition Root (registerMacosAuthDependencies)"]
        Reg["registerMacosAuthDependencies(GetIt)"]
    end

    subgraph DomainPorts["Domain & Persistence Ports"]
        Provider["MacosCredentialAuthProvider<br/>implements AuthProvider"]
        Store["MacosKeychainSessionStore<br/>implements SessionPort"]
    end

    subgraph ContextAndErrors["Value Objects & Typed Failures"]
        Ctx["MacosAuthContext<br/>(bundleId, teamId)"]
        Exc["MacosAuthException<br/>(code, message, recoverable)"]
    end

    subgraph TransportSeam["Shared Envelope & Native Boundary"]
        Channel["MacosAuthChannel<br/>(recoverableCodes, timeout=30s)"]
        Envelope["PlatformAuthEnvelope<br/>(zuraffa_auth_platform)"]
        Native["Native Embedder<br/>(ChannelInvoke function)"]
    end

    Reg -->|"LazySingleton AuthProvider"| Provider
    Reg -->|"LazySingleton SessionPort"| Store
    Reg -->|"Injects Channel + Context + Flavor"| Provider
    Reg -->|"Injects Channel + Context + Flavor"| Store
    Provider --> Ctx
    Store --> Ctx
    Channel --> Envelope
    Provider -->|"Synchronous Method Calls"| Channel
    Store -->|"Synchronous Method Calls"| Channel
    Envelope -->|"Maps Typed Failures"| Exc
    Envelope -->|"Invokes"| Native
```

Each exported module in `lib/src/` maintains a single responsibility without circular dependencies: `macos_auth_context.dart` holds the immutable `MacosAuthContext` record containing `bundleId` and `teamId`, while `macos_auth_exception.dart` defines `MacosAuthException` with its `code`, `message`, and `recoverable` flag. The barrel export `zuraffa_auth_macos.dart` exposes all six internal modules as a unified public API surface, ensuring that host applications can construct providers, stores, and custom channels without reaching outside the package namespace.

Sources: [zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L1-L11), [macos_auth_context.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_context.dart#L1-L8), [macos_auth_exception.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_exception.dart#L1-L12)

## Transport Envelope and macOS Error Taxonomy

Every platform invocation in the macOS adapter flows through `MacosAuthChannel.call(String method, Map<String, Object?> args)`, which delegates to the shared `PlatformAuthEnvelope` from `zuraffa_auth_platform` with a default timeout window of **30 seconds** and `MacosAuthException.new` as its `onTyped` factory. While the general mechanics of `PlatformAuthEnvelope`—such as converting thrown transport exceptions into `channel_error` and non-map payloads into `malformed_response`—are detailed in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing), the macOS adapter customizes native error classification via its `mapNativeError` hook (`_mapNativeError`) and its static `recoverableCodes` set.

Specifically, `MacosAuthChannel` defines `recoverableCodes` as `{'user_cancelled', 'interaction_not_allowed', 'timeout'}`. When a native error map arrives, `PlatformAuthEnvelope` first evaluates the core cross-platform mapping (`no_credentials` $\rightarrow$ `AuthException('invalid_credentials', message)`) before invoking `_mapNativeError`. Any other native error code is passed to `MacosAuthException(code, message, recoverable: recoverableCodes.contains(code))`, preserving the native error string verbatim while setting `recoverable` to `true` only for transient user interaction interruptions or timeouts.

| Native Code / Condition | Detection Layer | Resulting Exception Type | `recoverable` | Code Preservation | Architectural Rationale |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `no_credentials` | `PlatformAuthEnvelope._typedError` | `AuthException` (Core) | `false` (default) | Mapped to `invalid_credentials` | Normalizes missing credentials across all platforms |
| `user_cancelled` | `MacosAuthChannel._mapNativeError` | `MacosAuthException` | `true` | Verbatim (`user_cancelled`) | User dismissed the LocalAuthentication dialog; retryable |
| `interaction_not_allowed` | `MacosAuthChannel._mapNativeError` | `MacosAuthException` | `true` | Verbatim (`interaction_not_allowed`) | App inactive or biometric locked; user can retry |
| `timeout` | `PlatformAuthEnvelope` / Native | `MacosAuthException` | `true` | Verbatim (`timeout`) | 30s envelope window exceeded or native timeout |
| `keychain_unavailable` | `MacosAuthChannel._mapNativeError` | `MacosAuthException` | `false` | Verbatim (`keychain_unavailable`) | System keychain subsystem unreachable; non-recoverable |
| `entitlement_missing` | `MacosAuthChannel._mapNativeError` | `MacosAuthException` | `false` | Verbatim (`entitlement_missing`) | Missing Keychain Sharing / Data Protection entitlement |
| Unknown Native Code | `MacosAuthChannel._mapNativeError` | `MacosAuthException` | `false` | Verbatim (unmodified) | Fails closed without masking unseen native codes |

Sources: [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L9-L42), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L108), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L105-L205)

## Local Authorization Provider: Payload Mapping and Context Propagation

`MacosCredentialAuthProvider` implements the core `AuthProvider` contract with identifier `'macos-authorization'` (`defaultId`) and classification `AuthProviderKind.biometric`. Beyond the standard `channel`, `context`, `dataProtection`, and `id` constructor parameters, the provider centralizes request augmentation in `_contextArgs` (`{'bundleId': context.bundleId, 'teamId': context.teamId, 'dataProtection': dataProtection}`) and response validation in `_invoke` and `_tokenFrom`. Every remote call merges `_contextArgs` into the argument map, ensuring that the native LocalAuthentication handler receives both the Apple Team ID and the explicit Keychain flavor flag on `authorize`, `refreshCredential`, and `revokeCredential` requests.

When `signIn(AuthCredentials credentials)` dispatches `'authorize'`, it forwards `credentials.identifier`, `credentials.secret`, any additional `credentials.extras`, and `_contextArgs`. If the channel returns `null`, `_invoke` immediately raises a non-recoverable `MacosAuthException` with code `'empty_response'`. Otherwise, `_tokenFrom` extracts `accessToken` (requiring a `String` or throwing a non-recoverable `'malformed_response'` exception) and defaults `tokenType` to `'Bearer'` when omitted, while `signIn` requires `payload['subject']` to be a `String` before constructing an `AuthResult` containing the mapped `AuthToken`, `subject`, optional `displayName`, and optional `email`.

```mermaid
sequenceDiagram
    participant App as AuthService / Host App
    participant Prov as MacosCredentialAuthProvider
    participant Chan as MacosAuthChannel
    participant Env as PlatformAuthEnvelope
    participant Nat as Native Embedder

    App->>Prov: signIn(AuthCredentials)
    Prov->>Prov: Merge credentials + _contextArgs<br/>(bundleId, teamId, dataProtection)
    Prov->>Chan: call('authorize', args)
    Chan->>Env: call('authorize', args)
    Env->>Nat: invoke('authorize', args)
    alt Native Success Payload
        Nat-->>Env: {accessToken, subject, displayName, ...}
        Env-->>Chan: Decoded Map<String, Object?>
        Chan-->>Prov: Payload Map
        Prov->>Prov: Validate accessToken & subject via _tokenFrom
        Prov-->>App: AuthResult(token, subject, displayName, email)
    else Native Error / Null / Timeout
        Nat-->>Env: {error: {code, message}} or Timeout
        Env-->>Prov: Throws MacosAuthException / AuthException
    end
```

Token rotation via `refresh(AuthToken token)` invokes `'refreshCredential'` with the five `AuthToken` fields (`accessToken`, `refreshToken`, `tokenType`, `expiresAt`, `scope`) alongside `_contextArgs` and passes the resulting payload through `_tokenFrom`. Conversely, `signOut(AuthToken token)` invokes `'revokeCredential'` with `accessToken` and `_contextArgs` inside an unconditional `try { ... } catch (_) {}` wrapper, enforcing **best-effort revocation** semantics where neither typed `MacosAuthException` nor transport failures can ever propagate to the caller.

Sources: [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L10-L113), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L238-L320)

## Partition-Scoped Data-Protection Keychain Store

Session persistence in `MacosKeychainSessionStore` addresses two critical macOS security requirements simultaneously: **explicit keychain flavor declaration** (`dataProtection`, defaulting to `true` to select the modern macOS data-protection keychain rather than the legacy file-based keychain) and **partition-scoped access control** (`partitions: [context.bundleId]`). Every method on the store (`save`, `load`, `list`, `delete`) attaches `_flavorArgs` (`{'dataProtection': dataProtection}`) to its channel request, while write operations via `save` additionally pass `'partitions': [context.bundleId]`. At the native `SecItem` layer, `partitions` constrains `kSecUseDataProtectionKeychain` access groups to the specific application bundle identifier, preventing cross-application keychain reads even within the same Team ID.

All session entries are namespaced under `servicePrefix = 'zuraffa-auth.session.'` and serialized via `jsonEncode(session.toJson())`. Strict adherence to the `SessionPort` contract is enforced in `load` and `list`: `load(String id)` returns `null` if `secureRead` yields no string `value` or if `PortableSession.fromJson` throws during deserialization (such as malformed JSON), treating any corrupted entry as a clean signed-out state rather than crashing the application. Similarly, `list()` queries `'secureKeys'` with `prefix: servicePrefix`, filters out any keys that do not start with `servicePrefix`, and iterates through candidate IDs while silently discarding unreadable entries.

| `SessionPort` Method | Channel Method | Required Arguments | Partition-Scoped Write | Corruption / Missing Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `save(PortableSession)` | `secureWrite` | `key` (`zuraffa-auth.session.<id>`), `value` (JSON), `dataProtection`, `partitions: [bundleId]` | **Yes** (`partitions: [context.bundleId]`) | Propagates typed channel errors |
| `load(String id)` | `secureRead` | `key` (`zuraffa-auth.session.<id>`), `dataProtection` | No (Read operation) | Returns `null` on missing or malformed JSON |
| `list()` | `secureKeys` $\rightarrow$ `secureRead` | `prefix` (`zuraffa-auth.session.`), `dataProtection` | No (Enumeration + Read) | Skips foreign prefixes and corrupt entries |
| `delete(String id)` | `secureDelete` | `key` (`zuraffa-auth.session.<id>`), `dataProtection` | No (Delete operation) | Returns `payload?['deleted'] == true` (`false` if absent) |

Sources: [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L14-L82), [spec.md](specs/005-macos-auth-adapter/spec.md#L63-L78), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L322-L414)

## Native Channel Protocol Specification

Because `zuraffa_auth_macos` is a pure Dart package, the native macOS embedder interacts with the Dart layer strictly through the seven documented method names carried by `ChannelInvoke`. Both `MacosCredentialAuthProvider` and `MacosKeychainSessionStore` share the same injected `MacosAuthChannel` instance, passing structured `Map<String, Object?>` arguments and expecting either a success map or an `{'error': {'code': ..., 'message': ...}}` map in return.

| Protocol Method | Invoking Component | Input Arguments | Expected Success Payload | Behavioral Guarantee |
| :--- | :--- | :--- | :--- | :--- |
| `authorize` | `MacosCredentialAuthProvider.signIn` | `identifier`, `secret`, `...extras`, `bundleId`, `teamId`, `dataProtection` | `accessToken`, `subject`, `refreshToken?`, `tokenType?`, `expiresAt?`, `scope?`, `displayName?`, `email?` | Maps to typed `AuthResult`; validates `accessToken` & `subject` |
| `refreshCredential` | `MacosCredentialAuthProvider.refresh` | `accessToken`, `refreshToken?`, `tokenType`, `expiresAt?`, `scope?`, `bundleId`, `teamId`, `dataProtection` | `accessToken`, `refreshToken?`, `tokenType?`, `expiresAt?`, `scope?` | Maps to fresh `AuthToken`; validates `accessToken` |
| `revokeCredential` | `MacosCredentialAuthProvider.signOut` | `accessToken`, `bundleId`, `teamId`, `dataProtection` | Any (ignored) | Best-effort; all exceptions swallowed |
| `secureWrite` | `MacosKeychainSessionStore.save` | `key`, `value`, `dataProtection`, `partitions` | Any map (e.g., `{'written': true}`) | Writes JSON envelope scoped to `[bundleId]` |
| `secureRead` | `MacosKeychainSessionStore.load` | `key`, `dataProtection` | `{'value': String?}` or `null` | Returns `null` `PortableSession` if missing or corrupt |
| `secureKeys` | `MacosKeychainSessionStore.list` | `prefix`, `dataProtection` | `{'keys': List<String>}` | Enumerates keys matching `zuraffa-auth.session.` |
| `secureDelete` | `MacosKeychainSessionStore.delete` | `key`, `dataProtection` | `{'deleted': bool}` | Returns `true` only when `deleted == true` |

Sources: [README.md](packages/zuraffa_auth_macos/README.md#L25-L48), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L30-L94), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L27-L81)

## Dependency Injection and Composition Root Wiring

The composition root `registerMacosAuthDependencies` streamlines service registration on `GetIt` while enforcing fail-closed defaults when optional parameters are omitted. It resolves `dataProtection` to `true` by default and `MacosAuthContext` to `const MacosAuthContext(bundleId: 'unknown', teamId: 'unknown')` if no context is supplied. If `channel` is `null`, it constructs a guard `MacosAuthChannel` whose `invoke` callback throws a non-recoverable `MacosAuthException('channel_not_wired', ...)`. If a custom `timeout` `Duration` is provided alongside an existing `channel`, it wraps `channel.invoke` in a new `MacosAuthChannel` configured with that timeout so both registered singletons share identical timeout enforcement.

Both `AuthProvider` (resolved as `MacosCredentialAuthProvider`) and `SessionPort` (resolved as `MacosKeychainSessionStore`) are registered via `getIt.registerLazySingleton`, receiving the exact same `wired` channel instance, `resolvedContext`, and `flavor` (`dataProtection`). This guarantees that an end-to-end sign-in through `AuthService` and subsequent session persistence both operate over the same transport channel and declare identical data-protection and partition parameters.

Sources: [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L16-L52), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L416-L575), [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract)

## Verification and Behavioral Guarantees

The test suite in `test/macos_auth_adapter_test.dart` validates all 10 functional requirements (`FR-001` through `FR-010`) and 3 acceptance scenarios (`AC-1` through `AC-3`) using an in-memory `_ScriptedChannel` that records invocation order and argument maps. Mutation cycles documented in the TDD log specifically verify that dropping `dataProtection` from `MacosKeychainSessionStore.save` (Cycle 4), dropping `dataProtection` from `MacosCredentialAuthProvider` requests (Cycle 5), or misrouting `interaction_not_allowed` out of `recoverableCodes` (Cycle 3) immediately triggers test failures. Furthermore, the end-to-end restart scenario (`A3`) confirms that a `PortableSession` written via `secureWrite` in an initial `AuthService` instance is cleanly restored via `second.restore()` in a subsequent service instance even when live authorization returns `no_credentials`.

Sources: [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L454-L575), [cycle-log.md](specs/005-macos-auth-adapter/tdd/cycle-log.md#L37-L59), [traceability.md](specs/005-macos-auth-adapter/tdd/traceability.md#L13-L28)

## Next Steps in the Catalog

Having examined how the macOS adapter implements local authorization and partition-scoped data-protection Keychain persistence, continue through the platform adapter and extension documentation:
- **Compare Native Platform Trade-offs**: Review [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy) and [Android Adapter: Credential Manager Provider and Encrypted Session Store](14-android-adapter-credential-manager-provider-and-encrypted-session-store) to contrast Keychain accessibility constants and Android Keystore encryption with macOS partition lists.
- **Explore Adapter Authoring Patterns**: Read [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe) to see how the macOS constructor-plus-set pattern generalizes to new platform targets.
- **Review Underlying Subsystems**: Consult [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing), [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables), and [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry) for foundational details on transport envelopes and `PortableSession` serialization.