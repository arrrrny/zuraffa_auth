This page is the family's structural map: it explains why `zuraffa_auth` is split into a pure-Dart app-facing core, a shared envelope package, and four thin adapters, and how a single pair of abstract contracts — `AuthProvider` for identity and `SessionPort` for persistence — lets every backend swap in without the service knowing its name. Read it once and the remaining Deep Dive pages become instances of one pattern rather than six unrelated designs.

## The Three-Layer Shape

The architecture rests on a single inversion: **the app-facing package owns the contracts and the lifecycle, and everything platform-specific is injected from outside**. `zuraffa_auth` declares `AuthService`, the `AuthProvider` port, and the generated entities, and its only runtime dependencies are `zuraffa`, `zuraffa_session`, and the annotation pair — no Flutter, no firebase, no platform channel. `zuraffa_auth_platform` sits one level down as a pure-Dart mechanism library that depends on `zuraffa_auth` solely for `AuthException`, and the four adapters depend on both while owning every concrete transport detail.

```mermaid
flowchart TD
    App["Application code<br/>screens, view-models"] --> AS["AuthService<br/>signIn / restore / currentSession / signOut"]
    AS -->|depends on| AP["AuthProvider  (port)"]
    AS -->|depends on| SP["SessionPort  (zuraffa_session)"]
    AP -.->|implemented by| AN["AndroidCredentialAuthProvider"]
    AP -.->|implemented by| IO["IosCredentialAuthProvider"]
    AP -.->|implemented by| MA["MacosCredentialAuthProvider"]
    AP -.->|implemented by| FB["FirebaseAuthProvider"]
    SP -.->|implemented by| ASto["Android / iOS / macOS secure stores"]
    AN --> ENV["PlatformAuthEnvelope<br/>zuraffa_auth_platform"]
    IO --> ENV
    MA --> ENV
    FB --> ENV
    ENV --> CH["Injected channel / gateway seam"]
```

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L9-L16), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L25), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L1-L9)

The dependency direction is the load-bearing constraint. Because `AuthProvider` and `SessionPort` are declared in the core and implemented outward, the core compiles and tests with zero platform tooling — the shipped root suite runs entirely against in-memory doubles and a temporary directory. Because the envelope core imports the root only for `AuthException`, the adapters can share decode and timeout machinery without the root ever learning that adapters exist.

| Package | Layer role | Depends on | May import plugins? |
| --- | --- | --- | --- |
| `zuraffa_auth` | App-facing core: service, ports, entities, Firebase provider logic | `zuraffa`, `zuraffa_session`, annotations | No |
| `zuraffa_auth_platform` | Shared envelope mechanism | `zuraffa_auth` (for `AuthException`) | No |
| `zuraffa_auth_android` / `_ios` / `_macos` | Platform adapter: provider + secure store + taxonomy | core, platform core | No — channel is injected |
| `zuraffa_auth_firebase` | Platform adapter: channel + plugin-wired gateway | core, platform core, Flutter | Yes, in exactly one file |

Sources: [pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L10-L14), [pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L10-L14), [pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L10-L20), [README.md](README.md#L10-L17)

## The Two Seams That Everything Meets On

Every adapter in the family is a translation layer between one abstract contract and one injected transport function. The **provider seam** carries credentials in and a token bundle out; the **session seam** carries a `PortableSession` to and from durable storage. Neither mentions a platform, which is why a native embedder can be swapped for a scripted fake without touching the service.

```mermaid
flowchart LR
    subgraph Core["zuraffa_auth (pure Dart)"]
        SVC["AuthService"]
        I1["AuthProvider<br/>signIn / refresh / signOut"]
        I2["SessionPort<br/>save / load / list / delete"]
    end
    subgraph Adapter["Adapter package"]
        P["XxxCredentialAuthProvider"]
        S["XxxKeychain / SecureStore"]
        C["XxxAuthChannel"]
    end
    SVC --> I1
    SVC --> I2
    I1 -.-> P
    I2 -.-> S
    P --> C
    S --> C
    C --> N["Native embedder<br/>(documented protocol)"]
```

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50), [android_secure_session_store.dart](packages/zuraffa_auth_android/lib/src/android_secure_session_store.dart#L7-L16)

The provider port is deliberately small — `id`, `kind`, and three async methods — and its optional capability is a separate interface rather than a flag: `CredentialStreamProvider` adds `credentialStream` for exchange flows, and consumers probe with `is` instead of branching on provider type. The session port comes from `zuraffa_session`, and the core stores exactly one auth session under `sessionKey` as a single `authJson` storage entry, so persistence is portable JSON rather than a platform blob.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L65-L86), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L178), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L203)

## How an Adapter Is Built: Constructor Plus Set

The four adapters are structurally identical, and recognizing the shape is the fastest way to read any of them. Each channel is a constructor, a **recoverable-code set**, and a delegation to `PlatformAuthEnvelope`; each provider maps one method name to one native call and merges a context object into the arguments; each store implements all four `SessionPort` methods over `secureWrite`/`secureRead`/`secureKeys`/`secureDelete`.

| Adapter | Provider `id` | `kind` | Native sign-in method | Recoverable codes (plus `timeout`) |
| --- | --- | --- | --- | --- |
| Android | `android-credential` | `biometric` | `getCredential` | `user_cancelled`, `api_unavailable` |
| iOS | `ios-authorization` | `biometric` | `authorize` | `user_cancelled`, `biometry_lockout` |
| macOS | `macos-authorization` | `biometric` | `authorize` | `user_cancelled`, `interaction_not_allowed` |
| Firebase | `firebase-anonymous` / `-google` / `-apple` | `anonymous` / `oauth` | `signInAnonymously` / `signInWithGoogle` / `signInWithApple` | `user_cancelled`, `network_request_failed`, `too_many_requests` |

Sources: [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L9-L33), [ios_auth_channel.dart](packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart#L9-L33), [macos_auth_channel.dart](packages/zuraffa_auth_macos/lib/src/macos_auth_channel.dart#L9-L34), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L10-L39)

The envelope that all four delegate to is where the family's error discipline lives: a success payload decodes to a map, a native `{'error': {...}}` payload becomes the **caller's own** exception type via an injected factory, thrown transport failures wrap as non-recoverable `channel_error`, non-map payloads as `malformed_response`, and a call past the window (30 s by default) as recoverable `timeout`. The one cross-adapter mapping, `no_credentials` → `AuthException('invalid_credentials')`, lives in the core so no adapter can drift on it.

Sources: [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L107), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L78-L92), [android_auth_channel.dart](packages/zuraffa_auth_android/lib/src/android_auth_channel.dart#L27-L40)

Firebase is the instructive variation on the recipe: its sign-in logic is pure Dart and lives **in the core package** behind the abstract `FirebaseAuthGateway`, while the federated package owns the envelope-and-taxonomy channel, the plugin-wired gateway, and the composition root. That split is what lets the provider's dispatch, token lifecycle, and failure taxonomy be tested against an in-memory gateway, and it confines `firebase_auth`, `google_sign_in`, and `sign_in_with_apple` imports to a single file.

Sources: [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L15-L31), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L84), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L32), [firebase_auth_provider_test.dart](packages/zuraffa_auth/test/firebase_auth_provider_test.dart#L7-L21)

## Repository and Verification Shape

The monorepo mirrors the layers one directory per package, with specs kept alongside as the design record — six feature folders whose FRs and `traces:` lines name exactly the seams described above.

```
packages/
├── zuraffa_auth/            lib/src/{auth_service, domain/, firebase/}
├── zuraffa_auth_platform/   lib/src/platform_auth_envelope.dart
├── zuraffa_auth_android/    lib/src/{channel, provider, store, register}
├── zuraffa_auth_ios/        lib/src/{channel, provider, store, policy, register}
├── zuraffa_auth_macos/      lib/src/{channel, provider, store, register}
└── zuraffa_auth_firebase/   lib/src/{channel, plugins_gateway, register}
```

Sources: [README.md](README.md#L8-L17), [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L5-L10), [zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L5-L11), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L27-L29)

Verification follows the seams rather than the packages: the root suite proves the lifecycle and the Firebase dispatch over doubles, the platform suite proves every envelope path with a fake adapter exception, and each adapter suite drives a scripted channel that records calls and replays responses, errors, and latencies. The specs make the intent auditable — `006-platform-core` even requires the three adapter suites to pass byte-for-byte unchanged after the extraction, which is how a pure refactor is proven behavior-invisible.

Sources: [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L8-L23), [platform_auth_envelope_test.dart](packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart#L42-L59), [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L17-L34), [spec.md](specs/006-platform-core/spec.md#L26-L32)

## Where to Go Next

Continue into the core contracts with [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures), then follow the lifecycle in [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out) and the storage contract in [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry). For the adapter layer, the shared mechanism is dissected in [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](13-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) and the per-platform tables in [Error Taxonomy and Recoverability as Pure Data Tables](14-error-taxonomy-and-recoverability-as-pure-data-tables); the Firebase branch of the map continues at [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch). If you want the wiring mechanics before the internals, read [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract) and [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix) first.