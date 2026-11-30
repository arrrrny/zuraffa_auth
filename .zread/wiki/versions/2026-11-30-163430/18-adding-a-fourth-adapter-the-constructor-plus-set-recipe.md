The zuraffa_auth family ships three platform adapters — Android, iOS, and macOS — that all follow a **constructor-plus-set** recipe: every component (channel, provider, store) receives its dependencies through constructor injection, and a single `register*AuthDependencies` function wires them onto `GetIt` as lazy singletons. The fourth adapter — Firebase — both follows and extends this recipe, introducing a **gateway-plus-events** seam, a **multi-instance** registration pattern, and a deliberate **port extension** (`CredentialStreamProvider`). This page is the definitive guide for anyone adding a new adapter to the family: it dissects the recipe step by step, shows where the Firebase adapter diverges, and provides a reusable checklist.

Sources: [spec.md](specs/006-platform-core/spec.md#L26-L33), [spec.md](specs/007-firebase-auth-provider/spec.md#L14-L27)

## The Recipe at a Glance

Every adapter in the family is a **pure-Dart package** that speaks two port contracts — `AuthProvider` for identity and `SessionPort` for persistence — over one injected transport seam. The "constructor-plus-set" name captures the two-phase wiring: constructors receive the channel and context (the *constructor* phase), and the `register*AuthDependencies` function binds the constructed objects onto a `GetIt` container as lazy singletons (the *set* phase). No adapter imports Flutter, platform SDKs, or native code; the native embedder is a documented method/error protocol that hosts implement behind the injected channel.

```mermaid
flowchart LR
    subgraph Constructor Phase
        CH[Channel<br/>invoke + timeout]
        CTX[Context<br/>platform metadata]
        P[Provider<br/>AuthProvider]
        S[Store<br/>SessionPort]
        CH --> P
        CH --> S
        CTX --> P
    end
    subgraph Set Phase
        R[register*AuthDependencies<br/>GetIt]
        P --> R
        S --> R
    end
    R -->|lazy singleton| AI[AuthService<br/>consumes AuthProvider + SessionPort]
```

The diagram above shows the dependency flow: the channel and context are constructor-injected into the provider and store; the register function then places them on `GetIt` where the root `registerAuthDependencies` picks them up unchanged.

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L44), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216)

## Step 1 — The Typed Exception

Every adapter defines its own exception class — a three-field value object (`code`, `message`, `recoverable`) that implements `Exception`. This is the **only** exception type the adapter's channel ever throws; no raw `PlatformException` or plugin error escapes the boundary. The class is deliberately minimal: a const constructor, three final fields, and a `toString` that includes the code and recoverability flag for log readability.

| Adapter | Exception Class | Package |
| --- | --- | --- |
| Android | `AndroidAuthException` | `zuraffa_auth_android` |
| iOS | `IosAuthException` | `zuraffa_auth_ios` |
| macOS | `MacosAuthException` | `zuraffa_auth_macos` |
| Firebase | `FirebaseAuthException` | `zuraffa_auth` (core) |

The Firebase exception lives in the **core** package rather than the federated package because the `FirebaseAuthProvider` itself (which throws it) is app-facing pure Dart — the federated `zuraffa_auth_firebase` package only owns the plugin plumbing.

Sources: [android_auth_exception.dart](packages/zuraffa_auth_android/lib/src/android_auth_exception.dart#L1-L17), [firebase_auth_exception.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_exception.dart#L1-L27)

## Step 2 — The Context Value Object

Each platform adapter defines a **context** class carrying the app-identity metadata that the native side needs to authenticate the caller. This metadata is merged into every channel request by the provider. The context is always a `const` class with `final` fields and a `const` constructor requiring all fields — no defaults, no mutation.

| Adapter | Context Class | Fields | Purpose |
| --- | --- | --- | --- |
| Android | `AndroidAuthContext` | `packageName`, `signatureHash` | Android app identity |
| iOS | `IosAuthContext` | `bundleId`, `teamId` | iOS app identity |
| macOS | `MacosAuthContext` | `bundleId`, `teamId` | macOS app identity |
| Firebase | *(none)* | — | Firebase identifies via the SDK, not app metadata |

Firebase is the first adapter with **no context class**: the Firebase SDK handles app identity internally through `Firebase.initializeApp()`, so there is no metadata to merge into requests.

Sources: [android_auth_context.dart](packages/zuraffa_auth_android/lib/src/android_auth_context.dart#L1-L7), [ios_auth_context.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_context.dart#L1-L7), [macos_auth_context.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_context.dart#L1-L7)

## Step 3 — The Channel: Constructor Plus a Recoverable-Code Set

The channel is the heart of the recipe. After the `zuraffa_auth_platform` extraction (spec 006), every platform channel is a **thin delegate**: a constructor taking `invoke` (the transport seam) and `timeout` (default 30 s), a static `recoverableCodes` set (the taxonomy as pure data), and a `call` method that delegates to `PlatformAuthEnvelope`. The envelope handles success decode, native error payloads, thrown transport failures (`channel_error`), non-map payloads (`malformed_response`), the timeout window, and the universal `no_credentials` → `invalid_credentials` mapping.

```mermaid
flowchart TD
    CALL["channel.call(method, args)"] --> ENV["PlatformAuthEnvelope.call"]
    ENV -->|success| MAP["Map<String, Object?>?"]
    ENV -->|error payload| MAPERR["mapNativeError(code, msg)<br/>→ recoverableCodes lookup"]
    ENV -->|thrown| CHERR["channel_error<br/>non-recoverable"]
    ENV -->|timeout| TO["timeout<br/>recoverable"]
    ENV -->|no_credentials| INV["AuthException.invalidCredentials"]
    MAPERR --> EX["Adapter's typed exception"]
```

The diagram shows how `PlatformAuthEnvelope` centralises all error plumbing. Each adapter contributes only its `recoverableCodes` set and its exception factory (`onTyped`).

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L108), [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L9-L41)

### The Firebase Divergence: A Dual-Method Channel

The `FirebaseAuthChannel` is the first channel that implements **two** methods instead of one: `call` for request/response (identical to the platform envelope) and `events` for the long-lived credential-change stream. The `events` method wraps the injected `ChannelListen` seam in a `StreamTransformer` that decodes error payloads into typed `FirebaseAuthException` stream errors, wraps raw thrown errors as `channel_error`, and passes through `null` events (signed-out) and data maps unchanged. The constructor takes both `invoke` and `listen` — a breaking extension of the single-seam recipe.

| Aspect | Platform Channels (Android/iOS/macOS) | Firebase Channel |
| --- | --- | --- |
| Constructor params | `invoke`, `timeout` | `invoke`, `listen`, `timeout` |
| Methods | `call` only | `call` + `events` |
| Seam typedefs | `ChannelInvoke` | `ChannelInvoke` + `ChannelListen` |
| Envelope | `PlatformAuthEnvelope.call` | `PlatformAuthEnvelope.call` + custom `events` transformer |

Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L102), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L6-L18)

## Step 4 — The Provider: Constructor Injection of Channel + Context

The provider implements `AuthProvider` (`signIn`, `refresh`, `signOut`) and receives its channel and context via constructor injection. The constructor is `const` with sensible defaults: the context defaults to an "unknown" instance, and the `id` defaults to a `defaultId` constant. The provider merges context metadata into every request via a private `_contextArgs` getter, and `signOut` is always best-effort — every failure is swallowed in a `try/catch`.

The three platform providers are structurally identical: `signIn` calls a platform-specific method name (`getCredential` for Android, `authorize` for iOS/macOS), maps the payload into `AuthResult`, and throws `malformed_response` if the subject or access token is missing. `refresh` calls `refreshCredential` and maps the result into a fresh `AuthToken`.

Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L113), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L10-L110), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L10-L113)

### The Firebase Divergence: Method Dispatch + CredentialStreamProvider

`FirebaseAuthProvider` is the first provider that implements **two** interfaces: `AuthProvider` **and** `CredentialStreamProvider`. Its constructor takes a `FirebaseAuthGateway` (the dual-method seam) and a `FirebaseSignInMethod` enum (`anonymous`, `google`, `apple`) that selects which gateway method to dispatch to. The `id` defaults to `firebase-<method>` so all three instances coexist in one `AuthService`. The `credentialStream` getter wraps the gateway's `events('credentialChanges', …)` stream, mapping `{uid, idToken, …}` payloads to `AuthResult?` and treating a null `uid` or null `idToken` as signed-out.

| Aspect | Platform Providers | Firebase Provider |
| --- | --- | --- |
| Interfaces | `AuthProvider` | `AuthProvider` + `CredentialStreamProvider` |
| Constructor params | `channel`, `context`, `id` | `gateway`, `method`, `id` |
| Dispatch | Single method name | Enum-selected method name |
| `signIn` source | `credentials.identifier` + `secret` | `credentials.extras` only (plugin handles identity) |
| Extra capability | None | `credentialStream` (broadcast `Stream<AuthResult?>`) |

Sources: [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L194), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L46-L86)

## Step 5 — The Session Store: Constructor Injection + SessionPort Contract

The session store implements `SessionPort` (`save`, `load`, `list`, `delete`) and receives its channel via constructor injection. Every store persists `PortableSession` JSON envelopes through the channel's `secureWrite`/`secureRead`/`secureKeys`/`secureDelete` methods under a key prefix. The `load` method catches JSON decode failures and returns `null` (corrupt → signed-out, never throws), and `list` skips unreadable entries without losing the rest.

Platform-specific extensions: iOS adds an `IosKeychainPolicy` (validated at first write, `invalid_policy` for unknown values); macOS adds a `dataProtection` flag and partition-scoping to `context.bundleId`; Android uses the `auth-session:` prefix with no extra policy.

Sources: [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L11-L59), [ios_keychain_session_store.dart](packages/zuraffa_auth_ios/lib/src/ios_keychain_session_store.dart#L14-L90), [macos_keychain_session_store.dart](packages/zuraffa_auth_macos/lib/src/macos_keychain_session_store.dart#L14-L82)

### The Firebase Divergence: No Store of Its Own

The Firebase adapter registers **no `SessionPort`**. Session persistence is handled by the root `AuthService` through whatever `SessionPort` the host provides (e.g., `FileSessionStore`). The Firebase adapter only registers `AuthProvider` instances — the store is the host's responsibility, not the adapter's. This is a fundamental departure from the platform-adapter recipe where the store is always co-registered.

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

## Step 6 — The Composition Root: The Wired-or-Unwired Pattern

Every adapter's `register*AuthDependencies` function follows the same **wired-or-unwired** pattern: if the caller injects a channel, use it (optionally re-wrapping with a custom timeout); if not, construct a **stub channel** whose `invoke` throws a typed `channel_not_wired` error. This means an app can register the adapter at startup before the native transport is ready, and the first actual call will fail with a clear, typed diagnostic instead of a null-pointer crash.

```mermaid
flowchart TD
    REG["register*AuthDependencies(getIt, channel?, context?, timeout?)"]
    REG -->|channel == null| STUB["Stub channel<br/>invoke throws channel_not_wired"]
    REG -->|channel != null, timeout == null| PASS["Use channel as-is"]
    REG -->|channel != null, timeout != null| REWRAP["Re-wrap: new Channel(invoke, timeout)"]
    STUB --> REGALL["registerLazySingleton<AuthProvider>"]
    PASS --> REGALL
    REWRAP --> REGALL
    REGALL --> REGSTORE["registerLazySingleton<SessionPort>"]
```

The diagram shows the three-way branch inside every platform adapter's register function. The Firebase register function follows the same pattern but with `_UnwiredFirebaseGateway` instead of a stub channel.

Sources: [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L43), [register.dart](packages/zuraffa_auth_ios/lib/src/register.dart#L24-L48), [register.dart](packages/zuraffa_auth_macos/lib/src/register.dart#L26-L51)

### The Firebase Divergence: Multi-Instance Registration

`registerFirebaseAuthDependencies` is the first composition root that registers **three provider instances** sharing one gateway. It constructs a list of three `FirebaseAuthProvider` objects (anonymous, Google, Apple), registers the list as `List<AuthProvider>` for the root `registerAuthDependencies` to consume, and also registers each instance individually by name (`instanceName: provider.id`) so consumers can resolve a specific method. The unwired default is `_UnwiredFirebaseGateway`, a class that implements `FirebaseAuthGateway` with both `call` and `events` throwing `channel_not_wired`.

| Aspect | Platform Register Functions | Firebase Register Function |
| --- | --- | --- |
| Registrations | 1 `AuthProvider` + 1 `SessionPort` | 1 `List<AuthProvider>` + 3 named `FirebaseAuthProvider` |
| Unwired default | Stub channel (throws on `invoke`) | `_UnwiredFirebaseGateway` (throws on `call` + `events`) |
| Timeout knob | Yes (re-wraps channel) | No (timeout is on the channel, set by the caller) |
| Context knob | Yes | No (Firebase SDK handles identity) |
| Extra knobs | `policy` (iOS), `dataProtection` (macOS) | None |

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L54), [register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L14-L44)

## Step 7 — The Barrel Export

Every adapter package exposes a single barrel file (`lib/zuraffa_auth_<platform>.dart`) that exports all public symbols: the channel, context, exception, provider, store (if any), policy (if any), and the register function. The Firebase barrel additionally re-exports the core Firebase types (`FirebaseAuthProvider`, `FirebaseAuthGateway`, `FirebaseAuthException`, `FirebaseSignInMethod`, `CredentialStreamProvider`) from `zuraffa_auth` so consumers need only import the federated package.

Sources: [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L1-L11), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L1-L30)

## The Constructor-Plus-Set Checklist

Use this table as a step-by-step recipe when adding a new adapter. The "Firebase" column shows how the fourth adapter diverged — use it to anticipate which steps will need extension.

| Step | What to Build | Constructor Params | Firebase Divergence |
| --- | --- | --- | --- |
| 1 | Typed exception (`code`, `message`, `recoverable`) | — | Lives in core, not federated |
| 2 | Context value object (platform metadata) | All fields required, `const` | None — SDK handles identity |
| 3 | Channel (delegates to `PlatformAuthEnvelope`) | `invoke`, `timeout` | + `listen` for events; dual-method |
| 4 | Provider (`AuthProvider`) | `channel`, `context`, `id` | `gateway`, `method`, `id`; + `CredentialStreamProvider` |
| 5 | Session store (`SessionPort`) | `channel` (+ policy/flag) | None — host provides `SessionPort` |
| 6 | Register function (wired-or-unwired) | `getIt`, `channel?`, `context?`, `timeout?` | Multi-instance; `gateway?` only |
| 7 | Barrel export | — | Re-exports core Firebase types |

## Testing the Recipe

Every adapter's test suite follows the same structure: a **scripted fake** channel (or gateway) that records calls and replays canned responses/errors, groups for each FR (envelope decode, taxonomy, timeout, provider mapping, store contract, composition root), and an end-to-end acceptance journey (sign-in → persist → restore after restart). The Firebase adapter adds groups for the event-stream typing, plugin-error code normalisation, and the credential-stream semantics — but the scripted-fake pattern is identical.

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L20-L34), [firebase_auth_channel_test.dart](packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart#L295-L324), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L416-L468)

## Where to Go Next

- For the shared envelope machinery that every channel delegates to, see [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing).
- For the recoverable-code sets as pure data tables, see [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables).
- For how the Firebase provider dispatches the three sign-in methods, see [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch).
- For the plugin-wired gateway that bridges firebase_auth, google_sign_in, and sign_in_with_apple, see [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization).
- For the composition-root registration contract in depth, see [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract).