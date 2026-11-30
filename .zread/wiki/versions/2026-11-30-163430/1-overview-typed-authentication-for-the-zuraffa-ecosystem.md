`zuraffa_auth` is a **mono-repository of six federated Dart/Flutter packages** that together give an application one typed way to sign a user in, keep that sign-in alive across app restarts, and refresh the underlying token before it expires — without the application ever importing a platform SDK or a Firebase plugin directly. This page is the map: what the family contains, how the pieces relate, and where a beginner should read next. It deliberately stops short of API-level detail, which lives on the pages linked at the end.

Sources: [README.md](README.md#L1-L6), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L6)

## The Problem It Solves

Authentication code has a habit of leaking. A sign-in button in a Flutter app tends to drag in `firebase_auth`, `google_sign_in`, `sign_in_with_apple`, a Keychain wrapper, and a token-expiry calculation, all in the same widget file. The Zuraffa answer is a **port-and-adapter split**: one pure-Dart package owns the contract and the lifecycle, and everything platform-specific or vendor-specific is pushed out into a sibling package that plugs into that contract. The application writes against `AuthService` and `AuthProvider` only, so the same application code compiles unchanged whether the identity comes from a password server, Android Credential Manager, Apple authorization, or Firebase anonymous auth.

Three guarantees follow from that split, and they are the ones the rest of this wiki keeps returning to. A session **survives a restart**, because the service persists it through a `SessionPort` rather than in memory. A token **refreshes itself**, because reads pass through a refresh window instead of returning whatever is stored. And every failure is **typed**, because the port declares an `AuthException` with stable machine-readable codes rather than letting a plugin exception escape into the UI.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L14-L27)

## The Family at a Glance

The repository is a fleet, not a single package. Two members are **pure Dart** and run anywhere Dart runs; three are **platform adapters** that inject a channel; one is a **Flutter package** that carries plugin plumbing.

| Package | Role | Runtime |
| --- | --- | --- |
| `zuraffa_auth` | App-facing: `AuthService`, the `AuthProvider` port, session restore + auto-refresh, the Firebase provider's pure-Dart core | Pure Dart |
| `zuraffa_auth_platform` | Shared channel envelope the adapters build on: payload decode, timeout policy, typed-error plumbing | Pure Dart |
| `zuraffa_auth_android` | Credential-Manager-shaped provider + encrypted session store | Android |
| `zuraffa_auth_ios` | Apple-authorization provider + Keychain store with a declared accessibility policy | iOS |
| `zuraffa_auth_macos` | Local-authorization provider + partition-scoped data-protection Keychain store | macOS |
| `zuraffa_auth_firebase` | Anonymous/Google/Apple sign-in on the port + the credential stream token exchanges consume | Flutter (Firebase) |

Sources: [README.md](README.md#L8-L17), [zuraffa_auth_platform.dart](packages/zuraffa_auth_platform/lib/zuraffa_auth_platform.dart#L1-L4), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L1-L4)

Visually, the repository is a flat set of package directories under `packages/`, with the development records kept separately in `specs/`:

```
zuraffa_auth/
├── packages/
│   ├── zuraffa_auth/            ← app-facing port + AuthService + Firebase core
│   │   ├── lib/src/
│   │   │   ├── auth_service.dart
│   │   │   ├── domain/permission/auth_provider.dart
│   │   │   ├── domain/entities/{auth_token,auth_identity,auth_session}/
│   │   │   ├── firebase/{provider,gateway,exception}.dart
│   │   │   └── spec_conformance/spec_conformance.dart
│   │   └── example/             ← runnable Flutter demo app
│   ├── zuraffa_auth_platform/   ← shared channel envelope
│   ├── zuraffa_auth_android/    ← provider + secure store + register()
│   ├── zuraffa_auth_ios/        ← provider + keychain policy + store + register()
│   ├── zuraffa_auth_macos/      ← provider + keychain store + register()
│   └── zuraffa_auth_firebase/   ← plugin-wired gateway + register()
├── scripts/                     ← strip_fleet_overrides.sh, local_ci.sh, publish.sh …
└── specs/001…007/               ← one directory per feature, spec + plan + tasks + tdd
```

Sources: [README.md](README.md#L8-L17), [specs/001-auth-port/spec.md](specs/001-auth-port/spec.md#L1-L14)

## How the Pieces Relate

Read the diagram left to right. The application only ever touches `AuthService`. The service holds a map of providers keyed by id and a `SessionPort` for persistence. Each provider is an implementation of the `AuthProvider` port, and each implementation gets its data either from a platform channel (the Android/iOS/macOS adapters) or from an injected gateway (Firebase). The `zuraffa_auth_platform` envelope sits underneath every channel-based adapter so that decoding, timeouts, and error typing are written once rather than three times.

```mermaid
flowchart LR
    App["Your app<br/>(widgets, use cases)"]

    subgraph Core["zuraffa_auth — pure Dart"]
        AS["AuthService<br/>signIn · restore<br/>currentSession · refreshNow · signOut"]
        Port["AuthProvider port<br/>+ CredentialStreamProvider"]
        Ent["AuthToken · AuthIdentity<br/>AuthSession"]
    end

    subgraph Store["zuraffa_session"]
        SP["SessionPort<br/>(FileSessionStore, …)"]
    end

    subgraph Adapters["Adapters"]
        ENV["zuraffa_auth_platform<br/>PlatformAuthEnvelope"]
        A["android"]
        I["ios"]
        M["macos"]
        F["firebase<br/>(gateway + plugins)"]
    end

    App --> AS
    AS --> Port
    AS --> SP
    AS --> Ent
    Port -.implemented by.-> A
    Port -.implemented by.-> I
    Port -.implemented by.-> M
    Port -.implemented by.-> F
    A --> ENV
    I --> ENV
    M --> ENV
```

The arrows marked "implemented by" are the whole point of the design: the core depends on the *contract*, never on an adapter, which is why a new platform is added by writing a new sibling package rather than by editing the core.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L39-L55), [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L7-L25)

## The Five Things AuthService Does

`AuthService` is small on purpose. Its constructor takes an iterable of providers, an optional `SessionPort`, a storage key, and an injectable clock; everything else is one of five methods.

| Method | What it does | When you call it |
| --- | --- | --- |
| `signIn(providerId, credentials)` | Authenticates against the named provider, builds a session, persists it, returns it | On the sign-in screen |
| `restore()` | Reads the persisted session back with **no** refresh | Once at app start |
| `currentSession({refreshWindowMs})` | Returns the session, refreshing it first if expiry falls inside the window (default 60 s) | Before any authenticated call |
| `refreshNow()` | Forces a refresh immediately; throws when signed out | After a `401`, or on demand |
| `signOut()` | Revokes the token best-effort, then always clears the store | On the sign-out button |

Two behaviours surprise beginners in a good way. `restore()` never refreshes, so a restored session may already be expired — that is exactly why `currentSession()` exists. And `signOut()` swallows every revocation failure, because the local clear must be unconditional for security while revocation is only a courtesy.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L52-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

## Failures Are Data, Not Exceptions From Nowhere

Every rejection the core produces is an `AuthException` carrying a stable `code`. Because the codes are stable across releases, a UI can switch on them instead of parsing messages.

| Code | Raised when |
| --- | --- |
| `invalid_credentials` | The provider rejected the credentials |
| `refresh_failed` | The provider rejected the refresh token |
| `unknown_provider` | No provider is registered under the requested id |
| `not_signed_in` | `refreshNow()` ran with no persisted session |

The adapters extend this discipline with their own typed exceptions carrying a `recoverable` flag, and the shared envelope guarantees a native failure never escapes as a raw platform error. A notable detail: the envelope maps the native code `no_credentials` onto the core's `invalid_credentials` before any adapter-specific taxonomy runs, so all adapters agree on that one case.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [firebase_auth_exception.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_exception.dart#L1-L21), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L96-L107)

## Platform Support and Versioning

Shipping auth on a platform means adding that platform's adapter next to the app-facing package; the core and the envelope are platform-free.

| Package | Android | iOS | macOS | Pure Dart host |
| --- | --- | --- | --- | --- |
| `zuraffa_auth` | via adapter | via adapter | via adapter | yes |
| `zuraffa_auth_platform` | yes | yes | yes | yes |
| `zuraffa_auth_android` | yes | — | — | — |
| `zuraffa_auth_ios` | — | yes | — | — |
| `zuraffa_auth_macos` | — | — | yes | — |
| `zuraffa_auth_firebase` | yes | yes | yes | — |

The family ships **mono-version**: every member carries the same version number and in-family constraints move together on each fleet bump, so you never publish or pin a member on its own. The current version in-tree is `7.6.1`. Development happens against dev-only path overrides that only exist on the maintainer machine, which is why a fresh clone must run one strip script before anything else — that setup is covered on its own page rather than here.

Sources: [README.md](README.md#L19-L34), [README.md](README.md#L36-L53), [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L1-L16), [CHANGELOG.md](CHANGELOG.md#L1-L6)

## A Taste of the API

The entire integration is four lines. Note that the provider is *yours* — the package ships contracts, not identity backends.

```dart
final auth = AuthService(
  providers: [MyPasswordProvider()],     // any AuthProvider implementation
  sessions: FileSessionStore(storeDir),   // persistence via zuraffa_session
);

final session = await auth.signIn('kimi',
    AuthCredentials(identifier: 'ada', secret: 'pw'));

// after an app restart:
final restored  = await auth.restore();
final current   = await auth.currentSession();   // auto-refreshes if expired
```

The bundled example app is the same shape with a working demo provider and real file persistence, so you can kill and relaunch it and watch `restore()` bring the session back.

Sources: [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L8-L15), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L1-L34), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L36-L85)

## How This Repository Is Built

Two conventions shape everything in `specs/`. First, work is **spec-driven**: each feature gets a numbered directory holding a `spec.md` written against the `zuraffa-1.0` document grammar, plus a plan, a task list, and TDD records. A pure-Dart conformance guard audits those documents mechanically — checking the template pin, prioritized user stories, `**Type**` routing markers, layer contracts, the entity table, and a frozen list of normative phrases that a grammar refit may never redefine. Second, the fleet is **mono-versioned and gated locally**, with a scripted CI runner that executes the real workflow steps on your machine.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L1-L7), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L41-L96), [spec.md](specs/001-auth-port/spec.md#L96-L148)

## Where to Go Next

If you are new, follow this order — each page assumes only what the previous one established.

1. [Quick Start: First Sign-In, Restore, and Auto-Refresh](2-quick-start-first-sign-in-restore-and-auto-refresh) — the smallest end-to-end integration that actually persists.
2. [Fresh-Clone Setup and the Fleet Override Strip](3-fresh-clone-setup-and-the-fleet-override-strip) — do this first if you just cloned the repository.
3. [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix) — decide which members your app needs.
4. [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract) — wiring providers and stores onto `GetIt`.
5. [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out) — see every operation working in a real Flutter app.

When you want the *why* rather than the *how*, move into the Deep Dive with [Architecture Overview: Pure-Dart Port, Pluggable Providers, Platform Adapters](8-architecture-overview-pure-dart-port-pluggable-providers-platform-adapters), then [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures).