`zuraffa_auth_android` is the Android member of the federated auth family: a **pure-Dart** package that implements the root package's two typed contracts — `AuthProvider` for identity and `SessionPort` for persistence — on top of a single injected channel seam. There is no Kotlin, no Gradle, and no Flutter method-channel dependency inside the package; the native embedder is a documented method/error protocol that the host supplies, which is precisely what makes the whole adapter unit-testable against a scripted fake. This page covers the adapter's internal architecture, its wire protocol, its error and timeout policy, and the composition root that plugs it into `AuthService`.

Sources: [README.md](packages/zuraffa_auth_android/README.md#L1-L10), [spec.md](specs/003-android-auth-adapter/spec.md#L13-L22)

## The Package at a Glance

The library surface is deliberately small — six exported files, two of which are the behavioral subjects (provider and store), one is the transport wrapper, and the remainder are value types and the registration helper. Everything is re-exported from a single barrel so host code imports one URI.

```mermaid
graph TD
    subgraph host["Host application (Dart)"]
        APP["AuthService + GetIt"]
        NATIVE["Native embedder<br/>Kotlin / pigeon / FFI"]
    end
    subgraph pkg["zuraffa_auth_android"]
        REG["registerAndroidAuthDependencies"]
        PROV["AndroidCredentialAuthProvider<br/>implements AuthProvider"]
        STORE["AndroidSecureSessionStore<br/>implements SessionPort"]
        CH["AndroidAuthChannel<br/>call(method, args)"]
        CTX["AndroidAuthContext<br/>packageName + signatureHash"]
        EXC["AndroidAuthException<br/>code + recoverable"]
    end
    subgraph core["Published dependencies"]
        ENV["PlatformAuthEnvelope<br/>zuraffa_auth_platform"]
        AUTH["AuthProvider / AuthResult / AuthToken<br/>zuraffa_auth"]
        SESS["PortableSession / SessionPort<br/>zuraffa_session"]
    end
    APP --> REG
    REG --> PROV
    REG --> STORE
    PROV --> CH
    STORE --> CH
    PROV --> CTX
    CH --> ENV
    CH --> EXC
    PROV -.implements.-> AUTH
    STORE -.implements.-> SESS
    CH <-->|injected ChannelInvoke| NATIVE
```

The dependency direction is one-way and version-locked: the package pins `zuraffa`, `zuraffa_session`, `zuraffa_auth`, and `zuraffa_auth_platform` at the fleet mono-version, and a hygiene test asserts those constraints structurally against the sibling pubspecs rather than against literal strings, so an intentional fleet bump rewrites the files together instead of breaking the build.

Sources: [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L1-L11), [pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L1-L22), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L540-L573)

## One Seam, Two Contracts

The architectural premise is that Android-specific behavior reduces to exactly two things: *how a platform call is marshalled and decoded*, and *which native codes are recoverable*. Both live in `AndroidAuthChannel`; the provider and the store are then straightforward translators between platform payloads and domain objects. `AndroidAuthChannel` does not implement any transport itself — it holds an injected `ChannelInvoke` function plus a timeout, and delegates all decode/error/timeout mechanics to the shared `PlatformAuthEnvelope` from `zuraffa_auth_platform`, supplying only the Android taxonomy as a pure data set.

```dart
const AndroidAuthChannel({
  required this.invoke,
  this.timeout = const Duration(seconds: 30),
});

Future<Map<String, Object?>?> call(String method, Map<String, Object?> args) =>
    PlatformAuthEnvelope(
      invoke: invoke,
      timeout: timeout,
      onTyped: AndroidAuthException.new,
      mapNativeError: _mapNativeError,
    ).call(method, args);
```

Because the envelope is shared, the Android adapter inherits the family's decode and timeout semantics verbatim and contributes only two hooks: a constructor tear-off (`AndroidAuthException.new`) that builds the adapter's own typed failure, and a mapper that classifies native codes. The same seam design is what the iOS and macOS adapters reuse, which is why the shared machinery is documented separately in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing).

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L9-L41), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L56)

## The Channel Protocol

The native side is a method/error protocol with eight methods. Five serve credential lifecycle, three serve encrypted key-value persistence. The `packageName` and `signatureHash` context keys are merged into the credential-side requests so the native handler can bind the call to the calling app's identity.

| Method | Args | Result | Failure behavior |
| --- | --- | --- | --- |
| `getCredential` | `identifier`, `secret`, credential extras, `packageName`, `signatureHash` | token fields + `subject`, `displayName?`, `email?` | typed |
| `refreshCredential` | token fields + context | token fields | typed |
| `revokeCredential` | `accessToken` + context | ignored | swallowed by provider |
| `secureWrite` | `key`, `value` (JSON string) | ignored | typed |
| `secureRead` | `key` | `{value: String?}` | typed |
| `secureKeys` | `prefix` | `{keys: [String]}` | typed |
| `secureDelete` | `key` | `{deleted: bool}` | typed |

The token field set is identical in both directions — `accessToken`, `refreshToken?`, `tokenType`, `expiresAt?`, `scope?` — which is what lets a single private mapper (`_tokenFrom`) serve both sign-in and refresh.

Sources: [README.md](packages/zuraffa_auth_android/README.md#L22-L32), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L96-L112)

## Error Taxonomy and Timeout Policy

Recoverability on Android is a three-element allowlist; everything else is non-recoverable and has its code preserved verbatim. That "preserve verbatim" rule matters operationally: a native code the Dart side has never seen still reaches the app intact, so no diagnostic information is lost when the embedder evolves faster than the adapter.

| Native condition | Surfaced as | Recoverable | Origin |
| --- | --- | --- | --- |
| `no_credentials` | `AuthException('invalid_credentials')` | n/a (core type) | envelope core mapping |
| `user_cancelled`, `api_unavailable`, `timeout` | `AndroidAuthException` | yes | `recoverableCodes` |
| `crypto_failed`, any unknown code | `AndroidAuthException` | no | default branch |
| thrown transport failure | `AndroidAuthException('channel_error')` | no | envelope catch |
| call exceeds window | `AndroidAuthException('timeout')` | yes | envelope `onTimeout` |

Resolution order inside the envelope is fixed and worth internalizing: `no_credentials` is translated by the core *before* the adapter's taxonomy is consulted, so an adapter can never accidentally re-code it; then the adapter mapper runs; then the fallback wraps the code as non-recoverable. The timeout path uses a private `_EnvelopeTimeout` sentinel thrown from the `timeout` callback, which guarantees the sentinel is never observable outside `call`. The default window is 30 seconds, and a shorter one can be injected either directly on the channel or through the composition root.

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L10-L17), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L57-L107), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L103-L250)

## AndroidCredentialAuthProvider

The provider declares `id = 'android-credential'` and `kind = AuthProviderKind.biometric`, the enum member that marks a platform-credential-backed identity in the generated `AuthIdentity` model. Its three contract methods are thin: `signIn` merges credentials plus context and maps the payload, `refresh` re-maps a token payload, and `signOut` performs a deliberately unconditional best-effort revocation.

```mermaid
flowchart TD
    A["signIn(AuthCredentials)"] --> B["channel.call('getCredential',<br/>identifier + secret + extras + context)"]
    B --> C{"payload == null?"}
    C -- yes --> E1["throw AndroidAuthException<br/>empty_response, non-recoverable"]
    C -- no --> D["_tokenFrom(payload)"]
    D --> F{"accessToken is String?"}
    F -- no --> E2["throw AndroidAuthException<br/>malformed_response, non-recoverable"]
    F -- yes --> G{"subject is String?"}
    G -- no --> E3["throw AndroidAuthException<br/>malformed_response, non-recoverable"]
    G -- yes --> H["AuthResult(token, subject,<br/>displayName?, email?)"]
```

Two structural details are easy to miss. First, `_contextArgs` is spread into *every* non-revoke request through the private `_invoke` helper, so context propagation cannot be forgotten by a future call site. Second, `signOut` wraps the channel call in a bare `catch (_) {}` — the `AuthProvider` contract states sign-out never throws, and the adapter honors that even for typed failures such as `revoke_unsupported`.

Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L94), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L4-L4)

## AndroidAuthContext and the Identity Metadata Contract

`AndroidAuthContext` is a two-field value type — `packageName` and `signatureHash` — merged into every credential-side request. It defaults to the sentinel pair `('unknown', 'unknown')` in both the provider constructor and the composition root, which keeps the adapter constructible in tests and in hosts that have not yet wired app-identity plumbing, while making an unwired host visible in the request log rather than silently absent.

Sources: [android_auth_context.dart](packages/zuraffa_auth_android/lib/src/android_auth_context.dart#L1-L10), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L18-L25)

## AndroidSecureSessionStore

Persistence is `EncryptedSharedPreferences`-shaped key-value storage addressed by a single namespace prefix, `auth-session:`. The store serializes a `PortableSession` to JSON on `save`, and on `load` treats *any* decode failure as "no session" — a contract inherited from `zuraffa_session`, not an improvised shortcut, and the inline comment names the requirement so a future reader does not mistake it for a swallowed bug. `list` enumerates keys by prefix, filters foreign keys defensively, and skips unreadable entries while keeping the rest; `delete` reports the native `deleted` flag as a boolean.

| SessionPort method | Channel method | Key shape | Failure semantics |
| --- | --- | --- | --- |
| `save` | `secureWrite` | `auth-session:<id>` | typed exception propagates |
| `load` | `secureRead` | `auth-session:<id>` | corrupt or missing → `null` |
| `list` | `secureKeys` then `secureRead` per key | prefix `auth-session:` | unreadable entries skipped |
| `delete` | `secureDelete` | `auth-session:<id>` | returns `deleted == true` |

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L7-L59), [spec.md](specs/003-android-auth-adapter/spec.md#L64-L73)

## Composition Root

`registerAndroidAuthDependencies` registers the provider as `AuthProvider` and the store as `SessionPort` — the exact contracts the root `registerAuthDependencies` consumes — as lazy singletons. Its most useful property is the **unwired-channel sentinel**: when no channel is passed, the registration still succeeds but the injected `invoke` throws a non-recoverable `channel_not_wired` exception naming the fix. A missing-wiring mistake therefore surfaces at first use with an actionable message instead of a null-check crash at startup. Passing `timeout` alongside an existing channel rebuilds the channel with that window rather than mutating the caller's instance.

```dart
final channel = AndroidAuthChannel(invoke: myTransport.invoke);
final auth = AuthService(
  providers: [AndroidCredentialAuthProvider(channel: channel)],
  sessions: AndroidSecureSessionStore(channel: channel),
);
// or, on GetIt:
registerAndroidAuthDependencies(getIt, channel: channel);
```

| Parameter | Type | Default | Effect |
| --- | --- | --- | --- |
| `channel` | `AndroidAuthChannel?` | none → sentinel | the transport seam; omit only to get the fail-fast error |
| `context` | `AndroidAuthContext?` | `('unknown', 'unknown')` | app identity merged into credential requests |
| `timeout` | `Duration?` | channel's own (30 s) | rebuilds the channel with the given window |

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L11-L44), [README.md](packages/zuraffa_auth_android/README.md#L12-L20), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L421-L435)

## Verifying the Adapter Without a Device

Verification is entirely scripted: a test-side fake records method calls and argument maps, then replays responses, error payloads, and latencies. That single seam is enough to prove the full acceptance journey through the *real* root `AuthService` — sign-in produces a typed `AuthResult` and triggers `secureWrite`; a `user_cancelled` payload reaches the app as a recoverable typed error; and a brand-new service built over the same scripted persistence restores the session after a simulated restart in which `getCredential` now reports `no_credentials`. The feature's TDD record grades 21 behaviors as proven with a 100 mutation score and a PASS verification verdict, with real-device testing declared not applicable by design.

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L17-L34), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L437-L538), [verification.md](specs/003-android-auth-adapter/tdd/verification.md#L1-L19)

## Scope Boundaries

Three things are intentionally absent, and their absence is the design rather than a gap. The native embedder (Kotlin Credential Manager plus `EncryptedSharedPreferences` handlers) is out of scope — the channel *is* the seam. Transport wiring (Flutter method channel, pigeon, FFI) is not bundled, keeping the package transport-agnostic like the rest of the fleet. And multi-account persistence is excluded: the store owns exactly one `auth-session:` namespace, matching the root package's v1 single-session model.

Sources: [spec.md](specs/003-android-auth-adapter/spec.md#L110-L121)

## Where to Go Next

Having read the Android adapter, the natural progression is to compare it against its siblings and then against the shared machinery it depends on: [iOS Adapter: Apple-Authorization Provider and Keychain Accessibility Policy](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy) and [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain) show the same constructor-plus-set recipe with different taxonomies, while [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](18-adding-a-fourth-adapter-the-constructor-plus-set-recipe) generalizes it. For the envelope internals and the family-wide error tables, read [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables); for how a registered provider is driven at runtime, see [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out) and [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract).