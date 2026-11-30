`packages/zuraffa_auth_android` serves as the native Android integration layer for the `zuraffa_auth` ecosystem, translating platform Credential Manager operations and encrypted shared-preferences storage into the core `AuthProvider` and `SessionPort` contracts. Unlike traditional federated plugins that bind directly to Flutter Method Channels, this package is strictly **pure Dart and transport-agnostic**: all native communication flows through a single injected `AndroidAuthChannel` seam wrapping the shared `PlatformAuthEnvelope` machinery, allowing hosts to wire any transport (Flutter Method Channel, Pigeon, or FFI) while keeping the entire Dart surface fully testable against scripted fakes. By separating app identity metadata (`AndroidAuthContext`), typed native failures (`AndroidAuthException`), credential sign-in and token rotation (`AndroidCredentialAuthProvider`), and resilient session persistence (`AndroidSecureSessionStore`), the adapter ensures that Android-specific platform quirks never leak into the application domain layer.
Sources: [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L1-L11), [spec.md](specs/003-android-auth-adapter/spec.md#L13-L23), [pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L1-L15)

## Architectural Composition and Component Interaction

The Android adapter is structured around four collaborating primitives that sit between the host application's `AuthService` and the native Android runtime. `AndroidCredentialAuthProvider` implements the `AuthProvider` port to handle credential retrieval, token refresh, and best-effort revocation, while `AndroidSecureSessionStore` implements the `SessionPort` contract from `zuraffa_session` to persist and restore `PortableSession` envelopes. Both components depend exclusively on `AndroidAuthChannel`, which configures `PlatformAuthEnvelope` with the Android-specific exception factory and recoverable error set, and both credential requests are enriched with `AndroidAuthContext` fields (`packageName` and `signatureHash`). At the composition root, `registerAndroidAuthDependencies` binds these implementations as lazy singletons on `GetIt`, allowing the root `registerAuthDependencies` to resolve `AuthProvider` and `SessionPort` without any platform-specific branching.

```mermaid
graph TD
    HostApp["Host Application / AuthService"] -->|signIn / restore / refresh / signOut| Provider["AndroidCredentialAuthProvider<br/>(AuthProvider)"]
    HostApp -->|save / load / list / delete| Store["AndroidSecureSessionStore<br/>(SessionPort)"]
    Provider -->|getCredential / refreshCredential / revokeCredential| Channel["AndroidAuthChannel"]
    Store -->|secureWrite / secureRead / secureKeys / secureDelete| Channel
    Provider -->|packageName + signatureHash| Context["AndroidAuthContext"]
    Channel -->|invoke + timeout + onTyped + mapNativeError| Envelope["PlatformAuthEnvelope"]
    Envelope -->|native transport| Native["Native Android Embedder<br/>(Credential Manager + EncryptedSharedPreferences)"]
    Envelope -->|typed failures| Exception["AndroidAuthException<br/>(code, message, recoverable)"]
    Registry["registerAndroidAuthDependencies(GetIt)"] -.->|registers LazySingleton| Provider
    Registry -.->|registers LazySingleton| Store
```

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L11-L44), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L7-L29), [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L7-L17)

## The Android Channel Seam and Typed Failure Taxonomy

`AndroidAuthChannel` acts as the boundary object between the pure-Dart adapter logic and the native Android host. Rather than reimplementing transport decoding or timeout scheduling, it delegates to `PlatformAuthEnvelope` (from `zuraffa_auth_platform`), injecting `AndroidAuthException.new` as the `onTyped` factory and `_mapNativeError` as the `mapNativeError` hook. Default calls are bounded by a **30-second timeout window** (`Duration(seconds: 30)`), which can be overridden at channel construction or via `registerAndroidAuthDependencies`; if exceeded, `PlatformAuthEnvelope` raises a recoverable `timeout` exception. Native error payloads (`{'error': {'code': ..., 'message': ...}}`) are evaluated first by the core envelope's `no_credentials` normalization (which maps to the core `AuthException('invalid_credentials', ...)`) and then by `AndroidAuthChannel.recoverableCodes`, preserving unknown native codes verbatim while classifying them as non-recoverable.

| Native Code / Condition | Origin / Trigger | Resulting Exception | `recoverable` | Code Preserved |
| :--- | :--- | :--- | :--- | :--- |
| `no_credentials` | Envelope core mapping (`FR-003` core rule) | `AuthException` (`zuraffa_auth`) | `false` | Mapped to `invalid_credentials` |
| `user_cancelled` | `AndroidAuthChannel.recoverableCodes` | `AndroidAuthException` | `true` | Verbatim (`user_cancelled`) |
| `api_unavailable` | `AndroidAuthChannel.recoverableCodes` | `AndroidAuthException` | `true` | Verbatim (`api_unavailable`) |
| `timeout` | `PlatformAuthEnvelope` / `recoverableCodes` | `AndroidAuthException` | `true` | Verbatim (`timeout`) |
| `crypto_failed` | Unlisted native code fallback | `AndroidAuthException` | `false` | Verbatim (`crypto_failed`) |
| Unknown native code | Unlisted native code fallback | `AndroidAuthException` | `false` | Verbatim (original string) |
| Thrown transport error | `PlatformAuthEnvelope` catch block | `AndroidAuthException` | `false` | `channel_error` |
| Non-map response | `PlatformAuthEnvelope` type check | `AndroidAuthException` | `false` | `malformed_response` |
| Null response (in `_invoke`) | `AndroidCredentialAuthProvider._invoke` | `AndroidAuthException` | `false` | `empty_response` |

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L7-L41), [android_auth_exception.dart](packages/zuraffa_auth_android/lib/src/android_auth_exception.dart#L1-L16), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L108)

## Credential Manager Provider (`AndroidCredentialAuthProvider`)

`AndroidCredentialAuthProvider` implements `AuthProvider` with identifier `android-credential` (`defaultId`) and declares `AuthProviderKind.biometric`. Every outbound request automatically merges the provider's `AndroidAuthContext` (`packageName` and `signatureHash`, defaulting to `'unknown'` when omitted) via `_contextArgs`, ensuring the native Credential Manager backend can verify the calling Android application's package identity and signing certificate hash before releasing credentials. All responses pass through `_invoke`, which converts `null` payloads into a non-recoverable `AndroidAuthException('empty_response', ...)` and delegates token extraction to `_tokenFrom`, enforcing strict type checks on `accessToken` and `subject` to prevent malformed native payloads from entering the session state.

| Method | Channel Method | Outbound Arguments | Expected Payload Keys | Behavioral Guarantee |
| :--- | :--- | :--- | :--- | :--- |
| `signIn(credentials)` | `getCredential` | `identifier`, `secret`, `...credentials.extras`, `packageName`, `signatureHash` | `accessToken`, `subject`, `refreshToken?`, `tokenType?`, `expiresAt?`, `scope?`, `displayName?`, `email?` | Maps payload to `AuthResult`; throws non-recoverable `malformed_response` if `subject` or `accessToken` is missing |
| `refresh(token)` | `refreshCredential` | `accessToken`, `refreshToken`, `tokenType`, `expiresAt`, `scope`, `packageName`, `signatureHash` | `accessToken`, `refreshToken?`, `tokenType?`, `expiresAt?`, `scope?` | Maps payload into a fresh `AuthToken` (defaulting `tokenType` to `'Bearer'`) |
| `signOut(token)` | `revokeCredential` | `accessToken`, `packageName`, `signatureHash` | Any (ignored) | **Best-effort**: wraps `channel.call` in `try { ... } catch (_) {}` so sign-out never throws |

Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L113), [android_auth_context.dart](packages/zuraffa_auth_android/lib/src/android_auth_context.dart#L1-L7)

## Encrypted Session Store (`AndroidSecureSessionStore`)

`AndroidSecureSessionStore` implements `SessionPort` by mapping `PortableSession` objects to JSON strings persisted under the `auth-session:` key namespace (`keyPrefix`). All read and write operations route through `AndroidAuthChannel` (`secureWrite`, `secureRead`, `secureKeys`, `secureDelete`), delegating actual cryptographic protection to the native Android `EncryptedSharedPreferences` backend. To uphold the `SessionPort` resilience contract, `load(String id)` wraps `jsonDecode` and `PortableSession.fromJson` in a `try-catch` block that returns `null` upon encountering corrupted JSON or missing keys, while `list()` filters keys by `keyPrefix`, strips the prefix before calling `load`, and silently skips unparsable entries so a single corrupted record never breaks session enumeration.

| `SessionPort` Operation | Native Method Invoked | Key / Prefix Format | Corruption & Missing-Data Semantics |
| :--- | :--- | :--- | :--- |
| `save(PortableSession session)` | `secureWrite` | `key: "auth-session:<session.id>"`, `value: jsonEncode(session.toJson())` | Propagates typed channel exceptions |
| `load(String id)` | `secureRead` | `key: "auth-session:<id>"` | Returns `null` if payload is `null`, non-string, or fails JSON/`PortableSession` deserialization |
| `list()` | `secureKeys` then `secureRead` | `prefix: "auth-session:"` | Filters non-matching keys and skips entries where `load` returns `null` |
| `delete(String id)` | `secureDelete` | `key: "auth-session:<id>"` | Returns `payload?['deleted'] == true` (`false` if key was absent) |

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L11-L59), [spec.md](specs/003-android-auth-adapter/spec.md#L64-L73)

## Dependency Injection Composition Root (`registerAndroidAuthDependencies`)

Wiring the Android adapter into an application's `GetIt` container is handled by `registerAndroidAuthDependencies`. The function enforces fail-safe defaults at registration time: if no `channel` is provided, it constructs an `AndroidAuthChannel` whose `invoke` immediately throws a non-recoverable `AndroidAuthException('channel_not_wired', ...)`; if a `timeout` override is supplied alongside an existing `channel`, it wraps that channel's `invoke` in a new `AndroidAuthChannel` configured with the specified timeout. Both `AndroidCredentialAuthProvider` (registered as `AuthProvider`) and `AndroidSecureSessionStore` (registered as `SessionPort`) share the exact same `wired` channel instance and are registered as `registerLazySingleton` so repeated container lookups return the identical object instance.

```dart
// 1. Direct construction with AuthService
final channel = AndroidAuthChannel(
  invoke: myNativeTransport.invoke,
  timeout: const Duration(seconds: 15),
);
final auth = AuthService(
  providers: [
    AndroidCredentialAuthProvider(
      channel: channel,
      context: const AndroidAuthContext(
        packageName: 'com.example.app',
        signatureHash: 'ab12',
      ),
    ),
  ],
  sessions: AndroidSecureSessionStore(channel: channel),
);

// 2. Composition root registration on GetIt
registerAndroidAuthDependencies(
  getIt,
  channel: channel,
  context: const AndroidAuthContext(
    packageName: 'com.example.app',
    signatureHash: 'ab12',
  ),
);
```

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L44), [README.md](packages/zuraffa_auth_android/README.md#L12-L20)

## Behavioral Verification and Test Architecture

Verification of the Android adapter in `test/android_auth_adapter_test.dart` relies on `_ScriptedChannel`, an in-memory fake transport that records method invocations (`calls`), captures argument maps (`argsLog`), simulates latency (`latency`), and dispatches scripted handlers. The test suite systematically validates unit behaviors (`U1` through `U9`)—covering envelope decoding, error taxonomy classification, timeout propagation, payload mapping, best-effort revocation, store round-trips, `SessionPort` corruption handling, and `GetIt` lazy singleton identity—alongside three end-to-end acceptance journeys (`A1` through `A3`) that exercise the full `AuthService` lifecycle (sign-in to persistence, typed error propagation, and cross-restart session restoration).

| Test Group | Scope | Verified Contract / Acceptance Scenario |
| :--- | :--- | :--- |
| `U1`–`U3` | `AndroidAuthChannel` | Success map decoding, native error typing, taxonomy rules (`FR-002`), and 10ms vs 30s timeout enforcement (`FR-001`, `FR-003`) |
| `U4`–`U6` | `AndroidCredentialAuthProvider` | `getCredential` mapping + context merging (`FR-004`), `refreshCredential` token rotation (`FR-005`), and `revokeCredential` error swallowing (`FR-006`) |
| `U7`–`U8` | `AndroidSecureSessionStore` | `auth-session:` key prefixing and JSON round-trip (`FR-007`), corrupt/missing/null handling, prefix-filtered listing, and boolean deletion (`FR-008`) |
| `U9` | `registerAndroidAuthDependencies` | Registration of `AuthProvider` (`android-credential`) and `SessionPort` as identical lazy singletons (`FR-009`) |
| `A1`–`A3` | End-to-End `AuthService` | Full sign-in $\to$ `secureWrite` flow (`SC-003`), `user_cancelled` propagation through `AuthService`, and session restoration after restart |

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L17-L72), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L437-L538), [tasks.md](specs/003-android-auth-adapter/tasks.md#L15-L34)

## Next Steps in the Catalog

Having examined how the Android adapter bridges Credential Manager and `EncryptedSharedPreferences` through a single channel seam, continue through the platform adapter and core lifecycle documentation:

- **Preceding Context**: [Error Taxonomy and Recoverability as Pure Data Tables](13-error-taxonomy-and-recoverability-as-pure-data-tables) and [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing)
- **Core Service Integration**: [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out) and [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry)
- **Continue to Next Adapter**: [iOS Adapter: Apple Authorization Provider and Keychain Accessibility Policy](15-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy)
- **Compare & Extend**: [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](16-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain) and [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe)