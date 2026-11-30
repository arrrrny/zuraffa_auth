The zuraffa_auth family is not one package with feature flags — it is **six federated members** that all ship at the same version number, where one package is always mandatory (the app-facing core), one is an internal shared engine you never import directly, three are single-platform adapters, and one is a Flutter-only Firebase adapter. This page gives you the two things you need before writing any code: a map of who depends on whom, and a support matrix that tells you exactly which packages to put in your `pubspec.yaml` for the platforms you ship. Nothing here requires prior knowledge of the port, the service, or the channel protocol; those are covered on their own pages.

Sources: [README.md](README.md#L8-L17)

## The Family in One Picture

Read the arrows as "depends on." Everything in your app depends on `zuraffa_auth`; the platform adapters depend on both the core and the shared envelope package; the Firebase adapter sits on the same envelope but additionally drags in the Flutter SDK and the three sign-in plugins. The prerequisite for reading this diagram is only one idea: **an arrow pointing at a package means that package's version is constrained to the same fleet version**, so the graph is also the resolution order pub will walk.

```mermaid
graph TD
    APP["Your app / example app"]
    CORE["zuraffa_auth<br/>AuthService · AuthProvider port<br/>FirebaseAuthProvider core"]
    PLAT["zuraffa_auth_platform<br/>PlatformAuthEnvelope"]
    AND["zuraffa_auth_android"]
    IOS["zuraffa_auth_ios"]
    MAC["zuraffa_auth_macos"]
    FB["zuraffa_auth_firebase<br/>(Flutter)"]
    SESS["zuraffa_session (external)"]
    ZUR["zuraffa (external)"]
    PLUG["firebase_auth · google_sign_in<br/>sign_in_with_apple"]

    APP --> CORE
    APP -. "per shipped platform" .-> AND
    APP -.-> IOS
    APP -.-> MAC
    APP -.-> FB
    AND --> PLAT
    IOS --> PLAT
    MAC --> PLAT
    FB --> PLAT
    PLAT --> CORE
    CORE --> SESS
    CORE --> ZUR
    FB --> PLUG
```

Two structural facts fall straight out of that graph. First, `zuraffa_auth_platform` is a **transitive** dependency for adapter users: you add it only if you are writing a fourth adapter yourself, because the three shipped adapters already pull it. Second, `zuraffa_auth` sits below everything, which is why its exports are re-exported by the Firebase package and why every adapter can register against the same `AuthProvider` and `SessionPort` contracts.

Sources: [packages/zuraffa_auth_platform/pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L12-L14), [packages/zuraffa_auth_android/pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L10-L14), [packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29)

## What Each Package Owns

The cleanest mental split is **one mandatory core, one internal engine, three platform adapters, one Flutter adapter**. The table below is the whole family; the "You import it?" column is the one beginners most often get wrong — `zuraffa_auth_platform` appears in `pubspec.lock` for every adapter app but should almost never appear in your own `pubspec.yaml`.

| Package | Role in the family | Key exports | You import it? |
| --- | --- | --- | --- |
| `zuraffa_auth` | App-facing core: the port, the service, entities, and the pure-Dart Firebase provider | `AuthService`, `AuthProvider`, `AuthCredentials`/`AuthResult`, `AuthToken`/`AuthIdentity`/`AuthSession`, `FirebaseAuthProvider`, `FirebaseAuthGateway` | **Always** |
| `zuraffa_auth_platform` | Shared channel envelope: decode, typed-error plumbing, 30 s timeout policy | `PlatformAuthEnvelope`, `ChannelInvoke`, `ChannelListen` | Only when authoring a new adapter |
| `zuraffa_auth_android` | Credential-Manager-shaped provider + encrypted session store | `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidAuthChannel`, `AndroidAuthContext`, `registerAndroidAuthDependencies` | Android builds |
| `zuraffa_auth_ios` | Apple-authorization provider + Keychain store with a declared accessibility policy | `IosCredentialAuthProvider`, `IosKeychainSessionStore`, `IosKeychainPolicy`, `IosAuthChannel`, `registerIosAuthDependencies` | iOS builds |
| `zuraffa_auth_macos` | Local-authorization provider + data-protection Keychain store, partition-scoped | `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosAuthChannel`, `registerMacosAuthDependencies` | macOS builds |
| `zuraffa_auth_firebase` | Plugin-wired gateway + channel for anonymous/Google/Apple; the only Flutter member | `FirebasePluginsGateway`, `FirebaseAuthChannel`, `registerFirebaseAuthDependencies` | Firebase builds |

Every adapter package follows the identical file shape — a channel, a context, an exception type, a provider, a session store, and a `register.dart` composition root — which is what makes the family predictable once you have read one member. That uniformity is deliberate: the shared envelope was extracted precisely so a new adapter is "a constructor plus a set" rather than a copy of the decode logic.

Sources: [packages/zuraffa_auth/lib/zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L18-L24), [packages/zuraffa_auth_platform/lib/zuraffa_auth_platform.dart](packages/zuraffa_auth_platform/lib/zuraffa_auth_platform.dart#L1-L4), [packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L5-L10), [packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L5-L11), [packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L5-L10), [specs/006-platform-core/spec.md](specs/006-platform-core/spec.md#L15-L22)

## Platform Support Matrix

This is the matrix to screenshot. A dash means the package is not applicable on that platform — not "unsupported and broken," but structurally absent, because an iOS Keychain store has no meaning on Android. The one column that surprises people is **Pure Dart host**: the core and the envelope run anywhere Dart runs (CLI, server, tests), while the Firebase package cannot, because it declares a Flutter SDK constraint.

| Package | Android | iOS | macOS | Pure Dart host | Toolchain |
| --- | --- | --- | --- | --- | --- |
| `zuraffa_auth` | ✅ via adapter | ✅ via adapter | ✅ via adapter | ✅ | `dart` |
| `zuraffa_auth_platform` | ✅ | ✅ | ✅ | ✅ | `dart` |
| `zuraffa_auth_android` | ✅ | — | — | — | `dart` |
| `zuraffa_auth_ios` | — | ✅ | — | — | `dart` |
| `zuraffa_auth_macos` | — | — | ✅ | — | `dart` |
| `zuraffa_auth_firebase` | ✅ | ✅ | ✅ | — | `flutter` |

"✅ via adapter" is the phrase that needs unpacking, and it is the single most important thing on this page: **the adapters contain no native code at all.** Each one is pure Dart that calls a `ChannelInvoke` function you inject, and the native side (Kotlin, Swift, Objective-C) is a protocol you implement in your own embedder. So "support" means "the typed Dart half exists and is fully testable against a scripted fake," and shipping auth on a platform means adding that platform's adapter next to the core and wiring a channel into it. If you inject no channel, the adapter still constructs successfully but every call fails with a typed non-recoverable `channel_not_wired` error rather than crashing.

Sources: [README.md](README.md#L19-L34), [packages/zuraffa_auth_android/README.md](packages/zuraffa_auth_android/README.md#L7-L10), [packages/zuraffa_auth_android/lib/src/register.dart](packages/zuraffa_auth_android/lib/src/register.dart#L20-L31), [packages/zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L6-L16)

## Pick by Scenario

Beginners usually arrive with a platform target and a sign-in method, so here is the decision as a lookup table rather than a flowchart. Each row is a complete answer: the packages to add, and the provider id you will pass to `AuthService.signIn`.

| You are building… | Add these packages | Provider id(s) you sign in with |
| --- | --- | --- |
| A pure-Dart CLI/server with your own credentials | `zuraffa_auth` only | your own `AuthProvider.id` |
| An Android app on device credentials | `zuraffa_auth`, `zuraffa_auth_android` | `android-credential` |
| An iOS app on Sign in with Apple | `zuraffa_auth`, `zuraffa_auth_ios` | `ios-authorization` |
| A macOS app on LocalAuthentication | `zuraffa_auth`, `zuraffa_auth_macos` | `macos-authorization` |
| A Flutter app on Firebase (any platform Firebase supports) | `zuraffa_auth`, `zuraffa_auth_firebase` | `firebase-anonymous`, `firebase-google`, `firebase-apple` |
| A multiplatform app on device credentials | `zuraffa_auth` + one adapter per shipped platform | one id per adapter, all in one `AuthService` |
| A new platform (web, Windows, Linux) | `zuraffa_auth`, `zuraffa_auth_platform` | your new provider's id |

The ids are not arbitrary strings you invent: each adapter declares a `defaultId` constant, and the Firebase package derives its three ids from the method name (`firebase-<method>`), which is how three method instances coexist in a single service. Because `AuthService` indexes providers by id, adding a second adapter is purely additive — nothing about the first registration changes.

Sources: [packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L11-L24), [packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L11-L21), [packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L11-L23), [packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L41-L48), [packages/zuraffa_auth/lib/src/auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L50)

## Install: One Mono Version for the Whole Family

All six members carry the **same version** — currently `7.6.1` in every member pubspec — and in-family constraints move together on each fleet bump. In practice this means you never pick versions per package: you pick the fleet version once and add the members you need. The gate that enforces this is a script, not a convention, and it also checks that the root README's install snippet names the same version.

```yaml
dependencies:
  zuraffa_auth: ^7.6.1
  # add one adapter per platform you ship:
  zuraffa_auth_android: ^7.6.1
  zuraffa_auth_ios: ^7.6.1
  zuraffa_auth_macos: ^7.6.1
  # or the Firebase adapter (Flutter only):
  zuraffa_auth_firebase: ^7.6.1
```

One caveat worth knowing before you copy-paste from the repository README: its install block still reads `^7.3.2` while every member pubspec is at `7.6.1`, and the consistency script greps the README for the current fleet version — so treat the pubspec version as authoritative and expect that one documentation line to be stale until it is bumped. Also note that `zuraffa_auth_platform` is intentionally absent from the snippet: it arrives transitively with any adapter.

Sources: [README.md](README.md#L36-L53), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L9-L38), [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L6-L16), [packages/zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L3-L20)

## What Lands in Your App

A concrete tree makes the abstract matrix tangible. The repository is a flat federated monorepo — six sibling package directories, no root pubspec — and each member is independently analyzable, testable, and publishable. The example app lives inside the core package and is the only Flutter consumer in the repo, which is why CI excludes it from member runs.

```
packages/
├── zuraffa_auth/            # core + example/ (Flutter demo, publish_to: none)
│   └── lib/
│       ├── zuraffa_auth.dart
│       └── src/
│           ├── auth_service.dart
│           ├── domain/{permission,entities}/
│           ├── firebase/    # pure-Dart Firebase provider + gateway seam
│           └── spec_conformance/
├── zuraffa_auth_platform/   # lib/src/platform_auth_envelope.dart
├── zuraffa_auth_android/    # channel · context · exception · provider · store · register
├── zuraffa_auth_ios/        # + ios_keychain_policy.dart
├── zuraffa_auth_macos/      # same shape as android
└── zuraffa_auth_firebase/   # firebase_auth_channel · firebase_plugins_gateway · register
```

The CI matrix mirrors this layout one job per member, with a single `IS_FLUTTER_MEMBER` switch that routes `zuraffa_auth_firebase` through `flutter pub get` / `flutter analyze` / `flutter test` and everything else through the `dart` equivalents. That switch is the operational meaning of the "Toolchain" column in the support matrix: if you are choosing packages for a pure-Dart project, five of the six members resolve with the Dart SDK alone.

Sources: [README.md](README.md#L59-L80), [.github/workflows/test.yml](.github/workflows/test.yml#L31-L52), [.github/workflows/test.yml](.github/workflows/test.yml#L75-L100)

## Where to Go Next

If you have already chosen your packages, the natural next step is the end-to-end walkthrough that installs the dependencies, strips the maintainer-only dev overrides, and performs a first sign-in: [Quick Start: Dependencies, Override Stripping, and First Sign-In](2-quick-start-dependencies-override-stripping-and-first-sign-in). To understand why the family is shaped this way — the port, the adapters, and the deliberate "no native code in the Dart half" rule — read [What zuraffa_auth Solves and Why It Exists](1-what-zuraffa_auth-solves-and-why-it-exists).

From there the catalog branches by the package you picked. Core users continue with [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures) and [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out). Adapter authors should read [The Shared Channel Envelope: Decode, Timeout Policy, Typed-Error Plumbing](12-the-shared-channel-envelope-decode-timeout-policy-typed-error-plumbing) followed by [Adding a Fourth Adapter: The Constructor-Plus-Set Recipe](17-adding-a-fourth-adapter-the-constructor-plus-set-recipe). Firebase users go to [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](18-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) and [Firebase Real-Project Setup and Zero-Plugin-Import Guarantee](22-firebase-real-project-setup-and-zero-plugin-import-guarantee).