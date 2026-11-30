This page is the orientation point for the whole wiki: it explains the problem the `zuraffa_auth` family was built to remove, the single idea that shapes every package in the repository, and what you actually get when you adopt it. It deliberately stops short of API detail — the port contract, the refresh window, the channel envelope, and the Firebase gateway each have their own page in [Deep Dive](#). Read this page first if you are new to the repository; you need no prior knowledge of the Zuraffa ecosystem, and every term (port, adapter, federated, mono-version) is defined where it first appears.

## The Problem: Authentication Is Four Jobs, Not One

Most authentication codebases fail the same way: not because the sign-in call is hard, but because sign-in is only the first of four jobs, and each app ends up re-implementing the other three badly. The first job is **getting a credential** — a password server, an OAuth identity provider, a platform biometrics prompt, or a cloud identity service, each with its own SDK, its own error shapes, and its own idea of what a "user" is. The second job is **keeping the session alive**: access tokens expire, and a long-lived app must notice and refresh before the user sees a failure. The third job is **surviving a restart**: a phone is killed and relaunched constantly, and an app that cannot restore its session silently signs the user out. The fourth job is **failing legibly**: a cancelled sign-in, a rejected refresh token, and a missing provider are three completely different situations, and an app that collapses them into one `catch` cannot show the right UI or offer the right retry.

| Job | The question it answers | What breaks when every app writes its own |
| --- | --- | --- |
| Get a credential | *Who is this user, and what token proves it?* | Every backend integrates differently; the app layer fills up with vendor SDKs |
| Keep it fresh | *Is this token about to expire?* | Either no refresh (users get logged out) or a silent fallback to a stale token (a security liability) |
| Survive a restart | *Was I signed in last time?* | Re-prompting on every cold start, or an ad-hoc JSON blob with no schema |
| Fail legibly | *What kind of failure was that?* | One opaque exception type; the UI cannot distinguish "user cancelled" from "server down" |

The repository's own specification frames the second and fourth jobs as the reason the service exists at all: auto-refresh is described as "the difference between a session library and a security liability," and the typed failures are "what make it recoverable in UI flows." Failed sign-ins must persist nothing, and a refresh against a provider that is no longer registered must raise a typed error rather than quietly returning a stale token.

Sources: [spec.md](specs/001-auth-port/spec.md#L42-L63), [spec.md](specs/001-auth-port/spec.md#L84-L95)

## The Core Idea: One Pure-Dart Port, Adapters at the Edges

The design response is a **port-and-adapter** split (also called hexagonal architecture). A *port* is an abstract Dart interface that describes what the app needs without saying how it is delivered; an *adapter* is a concrete implementation of that port for one specific backend. In this repository the port is `AuthProvider` — three methods, `signIn`, `refresh`, and `signOut` — and everything the app talks to is that interface. The service that consumes the port, `AuthService`, is **pure Dart**: it has no platform channel, no plugin import, and no vendor SDK anywhere in its dependency graph, which is why it runs on any host Dart runs on and why its entire behavior is testable against scripted fakes.

The diagram below is the whole architecture on one page. Read it top-down: your app only ever calls the service; the service only ever calls the port and the session store; the adapters are the only things that know a platform exists. The prerequisite for reading it is just the vocabulary above — a *port* is the abstract interface in the middle, and an *adapter* is any box hanging off it.

```mermaid
flowchart TD
    App["Your app<br/>(Flutter or Dart)"] --> Svc["AuthService<br/>signIn · restore · currentSession<br/>refreshNow · signOut"]
    Svc --> Port["AuthProvider port<br/>abstract Dart interface"]
    Svc --> Store["SessionPort<br/>persistence via zuraffa_session"]
    Port --> A1["zuraffa_auth_android<br/>Credential Manager shaped"]
    Port --> A2["zuraffa_auth_ios<br/>Apple authorization shaped"]
    Port --> A3["zuraffa_auth_macos<br/>local authorization shaped"]
    Port --> A4["zuraffa_auth_firebase<br/>anonymous · Google · Apple"]
    A1 --> C1["injected channel<br/>your transport"]
    A2 --> C1
    A3 --> C1
    A4 --> C2["FirebaseAuthGateway<br/>plugin-wired"]
    C1 --> N1["native embedder<br/>Keychain · EncryptedSharedPreferences"]
    C2 --> N2["firebase_auth · google_sign_in<br/>sign_in_with_apple"]
    Store --> S1["FileSessionStore or a secure store<br/>single authJson entry"]
```

Two consequences of this shape are worth naming now, because they explain most of the repository's structure. First, the platform adapters are themselves pure Dart: they speak to the native world through **one injected channel seam** — a single `invoke` function the host supplies (a Flutter method channel, pigeon, or FFI are all acceptable) — and the native side is a *documented protocol*, not a compiled dependency. Second, because the adapters only differ in their error vocabulary, the shared machinery (decoding a payload, wrapping a transport failure, applying a timeout) was extracted into its own package rather than copied three times; the specification records that the iOS and Android channels "differ by exactly 10 lines (the taxonomy case labels)."

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L16), [README.md](packages/zuraffa_auth_android/README.md#L6-L10), [spec.md](specs/006-platform-core/spec.md#L13-L24)

## What the Service Actually Does For You

`AuthService` is small on purpose — five operations, each with a contract you can state in one sentence. The table below is the complete surface; the constructor takes your providers, an optional session store, and an optional clock, and if you supply no store it defaults to an in-memory one that is isolated per instance, which is what makes a freshly constructed service read as signed out.

| Operation | Contract in one sentence |
| --- | --- |
| `signIn(providerId, credentials)` | Authenticates against the provider registered under that id, persists the session, and returns it; an unknown id raises typed `unknown_provider` and nothing is persisted |
| `restore()` | Loads the persisted session after a restart without refreshing it; `null` when nothing was stored |
| `currentSession({refreshWindowMs})` | Returns the session, refreshing it first when expiry falls inside the window; `null` when signed out |
| `refreshNow()` | Forces a refresh; typed `not_signed_in` with no session, typed `refresh_failed` when the provider rejects the token |
| `signOut()` | Best-effort: attempts provider revocation, swallows its failures, and clears the persisted session unconditionally |

Identity mapping is canonical rather than provider-shaped: the session id is `auth-<providerId>-<subject>`, a missing display name falls back to the subject, and timestamps come from the injectable clock so creation stamps `createdAt == updatedAt` while a refresh bumps only `updatedAt`. The provider taxonomy is a closed enum — `password`, `oauth`, `apiKey`, `anonymous`, `biometric` — which is what lets a single service host a password provider and a biometrics provider side by side without either knowing about the other.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L110), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L1-L5), [spec.md](specs/001-auth-port/spec.md#L100-L148)

## The Federated Family

The repository is a **federated monorepo**: six published packages that depend on each other through hosted constraints, all carrying the same version number (7.6.1 in the current member pubspecs). *Mono-version* means the family releases as one unit — you never bump a single member, and in-family constraints move together on each fleet bump. The dependency arrows all point the same way, which is the visual proof that the app-facing package stays free of platform knowledge.

```mermaid
flowchart BT
    F["zuraffa_auth_firebase"] --> C["zuraffa_auth<br/>app-facing · pure Dart"]
    F --> P["zuraffa_auth_platform<br/>shared envelope"]
    AN["zuraffa_auth_android"] --> C
    AN --> P
    IO["zuraffa_auth_ios"] --> C
    IO --> P
    MA["zuraffa_auth_macos"] --> C
    MA --> P
```

| Package | Role | Runs where |
| --- | --- | --- |
| `zuraffa_auth` | `AuthService`, the `AuthProvider` port, session restore and auto-refresh, and the Firebase provider's pure-Dart core | Anywhere Dart runs |
| `zuraffa_auth_platform` | Shared channel envelope: decode, typed-error plumbing, timeout policy | Anywhere Dart runs |
| `zuraffa_auth_android` | Credential-Manager-shaped provider + encrypted session store | Android |
| `zuraffa_auth_ios` | Apple-authorization provider + Keychain store with a declared accessibility policy | iOS |
| `zuraffa_auth_macos` | Local-authorization provider + data-protection Keychain store, partition-scoped | macOS |
| `zuraffa_auth_firebase` | Anonymous/Google/Apple on the port + the credential stream token exchanges consume | Wherever Firebase runs |

The practical rule that follows from the table: shipping auth on a platform means adding that platform's adapter next to the app-facing package. The app-facing package and the platform core are pure Dart and run anywhere; the adapters inject the platform channel; the Firebase member is a Flutter package whose sign-in core is pure Dart but which carries the plugin plumbing. One deliberate exception to the "no vendor imports" rule is worth knowing up front: the Firebase adapter exists precisely so that `firebase_auth`, `google_sign_in`, and `sign_in_with_apple` become *its* implementation details, leaving the consuming app with zero direct imports of any of them.

Sources: [README.md](README.md#L8-L34), [pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L10-L14), [pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L10-L14), [README.md](packages/zuraffa_auth_firebase/README.md#L1-L13)

## Repository Layout

The tree below is the mental map for everything else in this wiki. `packages/` holds the six members; `specs/` holds the spec-driven development records that define each member's behavior; `scripts/` holds the local CI and publish gates; the example app lives inside the app-facing package.

```
zuraffa_auth/
├── packages/
│   ├── zuraffa_auth/            # AuthService, AuthProvider port, entities, Firebase core
│   │   ├── lib/src/
│   │   │   ├── auth_service.dart
│   │   │   ├── domain/permission/auth_provider.dart
│   │   │   ├── domain/entities/{auth_token,auth_identity,auth_session}/
│   │   │   ├── firebase/        # provider + gateway seam (pure Dart)
│   │   │   └── spec_conformance/
│   │   └── example/             # runnable Flutter demo (android/ios/macos)
│   ├── zuraffa_auth_platform/   # shared channel envelope
│   ├── zuraffa_auth_android/    # channel + provider + secure store + register()
│   ├── zuraffa_auth_ios/
│   ├── zuraffa_auth_macos/
│   └── zuraffa_auth_firebase/   # plugin-wired gateway + channel + register()
├── specs/                       # 001…007 spec-driven development records
├── scripts/                     # local_ci.sh, strip_fleet_overrides.sh, publish.sh …
└── .github/workflows/test.yml   # the package-matrix CI gate
```

Sources: [README.md](README.md#L1-L18), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L18-L25)

## Why It Is Shaped This Way

Four decisions explain almost every file you will meet later. Each is a direct answer to one of the four jobs above, and each is enforced by a test or a gate rather than by good intentions.

| Decision | The problem it removes | Where it is enforced |
| --- | --- | --- |
| A pure-Dart port with adapters at the edges | Vendor SDKs leaking into app code | `lib/` and `test/` are pure Dart; CI runs one OS lane because nothing is platform-conditional |
| Typed, machine-readable failures | One opaque exception the UI cannot branch on | `AuthException` codes (`invalid_credentials`, `refresh_failed`, `unknown_provider`, `not_signed_in`) are stable across releases |
| One `authJson` entry in the session store | Ad-hoc, unversioned session blobs | The store contract is a single portable entry; a missing entry reads as signed out |
| Mono-version federated release | Version skew between app and adapter | `scripts/check_fleet_versions.sh` runs as a CI job, so the policy is a gate and not prose |

The last row is the one newcomers trip over: the member pubspecs carry dev-only `dependency_overrides` pointing at sibling checkouts that exist only on the maintainer's machine, so a fresh clone must strip those two stanzas once before any `pub get`, `analyze`, `test`, or publish dry-run. That strip is idempotent and is the same blessed step CI performs.

Sources: [test.yml](.github/workflows/test.yml#L1-L12), [test.yml](.github/workflows/test.yml#L22-L29), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [README.md](README.md#L59-L80)

## Current Status: Healthy but Unconsumed

An honest orientation page should say who uses this today: nobody. The repository describes itself as "healthy but unconsumed" — every member builds, tests, and publishes as a first-class fleet member, with CI running analyze, test, and a publish dry-run per member, but no application currently consumes the API. The recorded reason is that the one prospective consumer removed a declared-but-never-imported dependency, and the stated condition for re-adoption is an app that ships an auth surface mapping onto `AuthService`/`AuthProvider` — sign-in, token auto-refresh, or adapter-backed stores — at the current mono version. For a newcomer this is good news rather than a warning: the surface is stable, fully specified, and covered by a test-first suite, so you are reading a settled design rather than a moving target.

Sources: [README.md](README.md#L82-L96), [spec.md](specs/001-auth-port/spec.md#L168-L177)

## Where to Go Next

The catalog is ordered so that each page assumes only the ones before it. If you are new, follow this path in order.

1. **[Quick Start: Dependencies, Override Stripping, and First Sign-In](2-quick-start-dependencies-override-stripping-and-first-sign-in)** — get a resolving workspace and your first successful sign-in, including the override strip that a fresh clone needs.
2. **[Choosing a Package: The Federated Family and Platform Support Matrix](3-choosing-a-package-the-federated-family-and-platform-support-matrix)** — decide which members your app actually needs, with the full platform support matrix.
3. **[The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](6-the-runnable-example-app-sign-in-restore-refresh-sign-out)** — watch the whole lifecycle work, including a session surviving an app restart.
4. **[The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures)** — read the exact contract you will implement or consume.
5. **[AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out)** — the semantics behind the five operations summarized above.

From there the wiki splits by role: platform engineers continue through the adapter pages, Firebase users through the Firebase pages, and maintainers through the engineering-practice pages.