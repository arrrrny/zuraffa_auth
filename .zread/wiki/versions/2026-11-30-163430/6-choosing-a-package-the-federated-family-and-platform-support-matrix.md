The `zuraffa_auth` repository is not a single monolithic package with conditional feature flags, but a **federated family of six Dart and Flutter packages** that share a single **mono-version** release number (`7.6.1`). Choosing the right packages comes down to understanding four distinct roles in the family: one mandatory **app-facing core** (`zuraffa_auth`), one **shared channel-envelope engine** (`zuraffa_auth_platform`) that is pulled in transitively by platform adapters, three **single-platform native adapters** (`zuraffa_auth_android`, `zuraffa_auth_ios`, `zuraffa_auth_macos`) that contain pure-Dart logic over an injected platform channel, and one **Flutter Firebase adapter** (`zuraffa_auth_firebase`) that encapsulates Firebase and third-party sign-in plugins behind the port. This page provides a clear decision framework, a complete platform support matrix, and concrete `pubspec.yaml` configurations so you can select only the packages your application actually targets.

Sources: [README.md](README.md#L1-L18), [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L1-L16), [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L13)

## How the Six Federated Members Relate
Before choosing individual packages from the list, it helps to see how the six packages depend on one another and where your application fits into the dependency graph. In the `zuraffa_auth` architecture, dependencies strictly flow **upward** from shared foundations toward your application: your app always depends on `zuraffa_auth`, platform adapters depend on both `zuraffa_auth` and `zuraffa_auth_platform`, and `zuraffa_auth_firebase` additionally depends on the Flutter SDK and the underlying Firebase sign-in plugins (`firebase_auth`, `google_sign_in`, `sign_in_with_apple`).

```mermaid
flowchart TD
    App["Your Application"]
    Core["zuraffa_auth<br/>(Pure Dart Core)"]
    Plat["zuraffa_auth_platform<br/>(Shared Channel Envelope)"]
    Android["zuraffa_auth_android<br/>(Android Adapter)"]
    Ios["zuraffa_auth_ios<br/>(iOS Adapter)"]
    Macos["zuraffa_auth_macos<br/>(macOS Adapter)"]
    Firebase["zuraffa_auth_firebase<br/>(Flutter Firebase Adapter)"]
    Session["zuraffa_session<br/>(External Session Port)"]
    Zuraffa["zuraffa<br/>(External DI / Core)"]
    Plugins["firebase_auth · google_sign_in<br/>sign_in_with_apple"]

    App --> Core
    App -.-> Android
    App -.-> Ios
    App -.-> Macos
    App -.-> Firebase
    Android --> Plat
    Ios --> Plat
    Macos --> Plat
    Firebase --> Plat
    Plat --> Core
    Core --> Session
    Core --> Zuraffa
    Firebase --> Plugins
```

Two architectural facts immediately simplify dependency selection. First, **you never need to list `zuraffa_auth_platform` in your application's `pubspec.yaml` unless you are building a fourth adapter yourself**—the three native adapters (`android`, `ios`, `macos`) and `zuraffa_auth_firebase` already declare `zuraffa_auth_platform: ^7.6.1` in their own `pubspec.yaml` files and pull it in transitively. Second, **five of the six packages are pure Dart** (`sdk: ^3.11.0`) and only `zuraffa_auth_firebase` requires the Flutter SDK (`flutter: '>=3.35.0'`) to host Firebase plugin plumbing.

Sources: [zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L9-L16), [zuraffa_auth_platform/pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L9-L14), [zuraffa_auth_android/pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L7-L14), [zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L6-L20)

## The Family at a Glance: Roles and Key Exports
Every package in the `zuraffa_auth` monorepo has a sharply defined responsibility and a predictable public API surface exported from its top-level barrel file. Understanding what each package owns—and whether your application code imports it directly—prevents common beginner mistakes such as importing `zuraffa_auth_platform` directly or expecting `zuraffa_auth_android` to run on iOS.

| Package | Role in the Family | Toolchain / SDK | Key Public Exports | Do You Add It Directly? |
| :--- | :--- | :--- | :--- | :--- |
| **`zuraffa_auth`** | App-facing core: `AuthService`, `AuthProvider` port, entities, and pure-Dart `FirebaseAuthProvider` | Pure Dart (`^3.11.0`) | `AuthService`, `AuthProvider`, `AuthCredentials`, `AuthResult`, `AuthSession`, `FirebaseAuthProvider`, `CredentialStreamProvider` | **Always** (Required for every app) |
| **`zuraffa_auth_platform`** | Shared channel envelope: payload decoding, 30s timeout policy, and typed-error factory plumbing | Pure Dart (`^3.11.0`) | `PlatformAuthEnvelope`, `ChannelInvoke`, `ChannelListen` | **Never directly** (Only when authoring a custom 4th adapter) |
| **`zuraffa_auth_android`** | Android adapter: Credential-Manager provider + `EncryptedSharedPreferences`-shaped session store | Pure Dart (`^3.11.0`) | `AndroidCredentialAuthProvider`, `AndroidSecureSessionStore`, `AndroidAuthChannel`, `AndroidAuthContext`, `registerAndroidAuthDependencies` | Only for **Android** targets |
| **`zuraffa_auth_ios`** | iOS adapter: Sign in with Apple provider + Keychain store with accessibility policy | Pure Dart (`^3.11.0`) | `IosCredentialAuthProvider`, `IosKeychainSessionStore`, `IosKeychainPolicy`, `IosAuthChannel`, `registerIosAuthDependencies` | Only for **iOS** targets |
| **`zuraffa_auth_macos`** | macOS adapter: LocalAuthentication provider + data-protection Keychain store | Pure Dart (`^3.11.0`) | `MacosCredentialAuthProvider`, `MacosKeychainSessionStore`, `MacosAuthChannel`, `MacosAuthContext`, `registerMacosAuthDependencies` | Only for **macOS** targets |
| **`zuraffa_auth_firebase`** | Flutter adapter: plugin-wired gateway for anonymous, Google, and Apple sign-in on Firebase Auth | Flutter (`>=3.35.0`) | `FirebasePluginsGateway`, `FirebaseAuthChannel`, `registerFirebaseAuthDependencies` | Only for **Firebase** targets |

Sources: [README.md](README.md#L8-L17), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L18-L25), [zuraffa_auth_platform.dart](packages/zuraffa_auth_platform/lib/zuraffa_auth_platform.dart#L1-L5), [zuraffa_auth_android.dart](packages/zuraffa_auth_android/lib/zuraffa_auth_android.dart#L1-L11), [zuraffa_auth_ios.dart](packages/zuraffa_auth_ios/lib/zuraffa_auth_ios.dart#L1-L12), [zuraffa_auth_macos.dart](packages/zuraffa_auth_macos/lib/zuraffa_auth_macos.dart#L1-L11), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L1-L30)

## Platform Support Matrix
The table below maps every package in the repository against the platforms on which it is designed to operate. When a cell reads **"✅ via adapter"**, it means the core package itself is 100% platform-agnostic pure Dart and gains native platform capabilities when paired with that platform's adapter package and a host-injected channel implementation.

| Package | Android | iOS | macOS | Pure Dart Host (CLI / Server / Test) | Required Toolchain |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`zuraffa_auth`** | ✅ via adapter | ✅ via adapter | ✅ via adapter | ✅ Native support | `dart` |
| **`zuraffa_auth_platform`** | ✅ | ✅ | ✅ | ✅ Native support | `dart` |
| **`zuraffa_auth_android`** | ✅ Native target | — Not applicable | — Not applicable | ✅ Testable via fake channel | `dart` |
| **`zuraffa_auth_ios`** | — Not applicable | ✅ Native target | — Not applicable | ✅ Testable via fake channel | `dart` |
| **`zuraffa_auth_macos`** | — Not applicable | — Not applicable | ✅ Native target | ✅ Testable via fake channel | `dart` |
| **`zuraffa_auth_firebase`** | ✅ Flutter target | ✅ Flutter target | ✅ Flutter target | — Requires Flutter SDK | `flutter` |

A critical insight for beginners is understanding **why the native adapters are pure Dart packages**. None of `zuraffa_auth_android`, `zuraffa_auth_ios`, or `zuraffa_auth_macos` contain compiled Kotlin, Swift, or Objective-C binaries; instead, each package defines a typed Dart `Channel` class that accepts an injected `invoke` function (`ChannelInvoke`). Your host application (or native embedder) supplies the transport bridge (such as a Flutter MethodChannel, Pigeon interface, or FFI call), and the adapter handles all argument serialization, timeout enforcement, and typed error mapping in pure Dart.

Sources: [README.md](README.md#L19-L35), [zuraffa_auth_android/README.md](packages/zuraffa_auth_android/README.md#L7-L10), [zuraffa_auth_ios/README.md](packages/zuraffa_auth_ios/README.md#L7-L8), [zuraffa_auth_macos/README.md](packages/zuraffa_auth_macos/README.md#L7-L8), [platform_auth_envelope.dart](packages/zuraffa_auth_platform/lib/src/platform_auth_envelope.dart#L5-L18)

## Visualizing the Monorepo Package Layout
In the repository tree, the six federated packages sit side by side under `packages/`. Notice that even though the native adapters target specific operating systems, their internal directory layout is identical: a channel definition, a context object, a typed exception class, an `AuthProvider` implementation, a `SessionPort` implementation, and a `register.dart` composition root.

```text
packages/
├── zuraffa_auth/                  # [Always Required] Pure-Dart Core + Example App
│   ├── lib/
│   │   ├── zuraffa_auth.dart      # Exports AuthService, AuthProvider, Entities, FirebaseAuthProvider
│   │   └── src/
│   │       ├── auth_service.dart
│   │       ├── domain/            # AuthProvider port & AuthToken/AuthIdentity/AuthSession
│   │       └── firebase/          # Pure-Dart FirebaseAuthProvider & FirebaseAuthGateway
│   └── example/                   # Runnable Flutter demo (publish_to: none)
│
├── zuraffa_auth_platform/         # [Transitive] Shared PlatformAuthEnvelope
│   └── lib/
│       └── src/platform_auth_envelope.dart
│
├── zuraffa_auth_android/          # [Android Only] Credential Provider + Secure Store
│   └── lib/src/
│       ├── android_auth_channel.dart
│       ├── android_auth_context.dart
│       ├── android_credential_auth_provider.dart
│       ├── android_secure_session_store.dart
│       └── register.dart
│
├── zuraffa_auth_ios/              # [iOS Only] Apple Provider + Keychain Store
│   └── lib/src/
│       ├── ios_auth_channel.dart
│       ├── ios_credential_auth_provider.dart
│       ├── ios_keychain_policy.dart
│       ├── ios_keychain_session_store.dart
│       └── register.dart
│
├── zuraffa_auth_macos/            # [macOS Only] LocalAuth Provider + Keychain Store
│   └── lib/src/
│       ├── macos_auth_channel.dart
│       ├── macos_credential_auth_provider.dart
│       ├── macos_keychain_session_store.dart
│       └── register.dart
│
└── zuraffa_auth_firebase/         # [Flutter / Firebase Only] Plugin-Wired Gateway
    └── lib/
        ├── zuraffa_auth_firebase.dart
        └── src/
            ├── firebase_auth_channel.dart
            ├── firebase_plugins_gateway.dart
            └── register.dart
```

Sources: [README.md](README.md#L8-L17), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L25), [zuraffa_auth_platform.dart](packages/zuraffa_auth_platform/lib/zuraffa_auth_platform.dart#L1-L5), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L1-L30)

## Choosing Packages by Application Scenario
Because `AuthService` indexes providers by their unique `id` string, each adapter ships with a predefined default provider ID (or three IDs in the case of Firebase). Use the decision table below to match your project requirements to the exact `pubspec.yaml` entries and provider IDs you will pass to `AuthService.signIn(...)`.

| If You Are Building… | Packages to Add in `pubspec.yaml` | Default `AuthProvider.id`(s) | Session Persistence Backend |
| :--- | :--- | :--- | :--- |
| **Pure-Dart CLI / Backend / Custom Auth** | `zuraffa_auth` (and `zuraffa_session` for `FileSessionStore`) | Your custom `AuthProvider.id` | In-memory or `FileSessionStore` |
| **Android Mobile App (Device Credentials)** | `zuraffa_auth`, `zuraffa_auth_android` | `'android-credential'` | `AndroidSecureSessionStore` (`EncryptedSharedPreferences`) |
| **iOS Mobile App (Sign in with Apple)** | `zuraffa_auth`, `zuraffa_auth_ios` | `'ios-authorization'` | `IosKeychainSessionStore` (Keychain + accessibility policy) |
| **macOS Desktop App (LocalAuthentication)** | `zuraffa_auth`, `zuraffa_auth_macos` | `'macos-authorization'` | `MacosKeychainSessionStore` (Data-protection Keychain) |
| **Flutter App Using Firebase Auth** | `zuraffa_auth`, `zuraffa_auth_firebase` | `'firebase-anonymous'`, `'firebase-google'`, `'firebase-apple'` | Pluggable `SessionPort` (e.g., `FileSessionStore` or custom encrypted store) |
| **Multiplatform App (Android + iOS + macOS)** | `zuraffa_auth` + the adapter for each shipped platform | One ID per active platform adapter | Active platform's secure store via DI |
| **New Platform (Web, Windows, Linux)** | `zuraffa_auth`, `zuraffa_auth_platform` | Your custom provider's `id` | Custom `SessionPort` implementation |

Sources: [android_credential_auth_provider.dart](packages/zuraffa_auth_android/lib/src/android_credential_auth_provider.dart#L10-L25), [ios_credential_auth_provider.dart](packages/zuraffa_auth_ios/lib/src/ios_credential_auth_provider.dart#L10-L22), [macos_credential_auth_provider.dart](packages/zuraffa_auth_macos/lib/src/macos_credential_auth_provider.dart#L10-L24), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L41-L61), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33)

## Package Comparison: Native Adapters vs. Firebase Adapter
While `zuraffa_auth_android`, `zuraffa_auth_ios`, `zuraffa_auth_macos`, and `zuraffa_auth_firebase` all implement the `AuthProvider` port, they differ in how they connect to the native world, what session store they provide out of the box, and what extra capabilities they expose.

| Feature / Property | `zuraffa_auth_android` | `zuraffa_auth_ios` | `zuraffa_auth_macos` | `zuraffa_auth_firebase` |
| :--- | :--- | :--- | :--- | :--- |
| **Sign-In Methods** | Credential Manager (`getCredential`) | Apple Authorization (`authorize`) | Local Authorization (`authorize`) | Anonymous, Google, Apple (`signIn*`) |
| **Transport Mechanism** | Injected `AndroidAuthChannel` | Injected `IosAuthChannel` | Injected `MacosAuthChannel` | `FirebaseAuthGateway` (`FirebasePluginsGateway`) |
| **Built-in Session Store** | `AndroidSecureSessionStore` | `IosKeychainSessionStore` | `MacosKeychainSessionStore` | None bundled (uses injected `SessionPort`) |
| **Store Configuration** | `AndroidAuthContext` (`packageName`, `signatureHash`) | `IosKeychainPolicy` (`whenUnlocked`, `afterFirstUnlock`, `always`) | `dataProtection: true` + partition-scoped `bundleId` | Application-provided `SessionPort` |
| **Event Stream Support** | No (request/response only) | No (request/response only) | No (request/response only) | Yes (`CredentialStreamProvider.credentialStream`) |
| **Composition Root Helper** | `registerAndroidAuthDependencies` | `registerIosAuthDependencies` | `registerMacosAuthDependencies` | `registerFirebaseAuthDependencies` |

Sources: [zuraffa_auth_android/README.md](packages/zuraffa_auth_android/README.md#L12-L38), [zuraffa_auth_ios/README.md](packages/zuraffa_auth_ios/README.md#L10-L51), [zuraffa_auth_macos/README.md](packages/zuraffa_auth_macos/README.md#L10-L47), [zuraffa_auth_firebase/README.md](packages/zuraffa_auth_firebase/README.md#L15-L83), [firebase_auth_provider.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_provider.dart#L31-L136)

## Step-by-Step: Configuring `pubspec.yaml` for Your Target
Selecting your packages in `pubspec.yaml` is straightforward because the entire family adheres to a strict **mono-version policy** (`7.6.1`). Every package shares the exact same version number, and internal family constraints move in lockstep on every release.

### Step 1: Start with the Mandatory Core
Every application—regardless of platform—requires `zuraffa_auth`. If you also want persistent sessions across app restarts using the standard file-based store, add `zuraffa_session`.
```yaml
dependencies:
  zuraffa_auth: ^7.6.1
  zuraffa_session: ^7.6.1
```

### Step 2: Add Only the Adapters for the Platforms You Ship
Add the specific adapter packages that match your target operating systems or backend provider. Because all members share a single fleet version, you never mix and match version numbers across packages.
```yaml
dependencies:
  zuraffa_auth: ^7.6.1
  # Add native platform adapters for the devices you ship:
  zuraffa_auth_android: ^7.6.2 # (use current fleet version ^7.6.1)
  zuraffa_auth_ios: ^7.6.1
  zuraffa_auth_macos: ^7.6.1
  # OR add the Flutter Firebase adapter (never import firebase_auth,
  # google_sign_in, or sign_in_with_apple directly in your app):
  zuraffa_auth_firebase: ^7.6.1
```

### Step 3: Run `pub get` (or Strip Overrides First if Cloning the Monorepo)
If you are consuming the packages from `pub.dev`, running `dart pub get` (for pure-Dart packages) or `flutter pub get` (when using `zuraffa_auth_firebase`) completes the setup. If you are working inside a fresh clone of this monorepo, the member `pubspec.yaml` files contain maintainer-only `dependency_overrides` pointing to local sibling checkouts that must be stripped once before running `pub get`.

Sources: [README.md](README.md#L36-L80), [PUBLISH.md](PUBLISH.md#L32-L64), [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L6-L16)

## Common Pitfalls When Choosing Packages
Beginners integrating `zuraffa_auth` frequently encounter three avoidable pitfalls when selecting packages:
1. **Adding `zuraffa_auth_platform` explicitly to `pubspec.yaml`**: You do not need `zuraffa_auth_platform` in your app's dependencies when using `zuraffa_auth_android`, `zuraffa_auth_ios`, `zuraffa_auth_macos`, or `zuraffa_auth_firebase`; each adapter already depends on `zuraffa_auth_platform` transitively. You only add `zuraffa_auth_platform` directly when implementing a fourth platform adapter from scratch.
2. **Importing Firebase plugins directly alongside `zuraffa_auth_firebase`**: `zuraffa_auth_firebase` wraps `firebase_auth`, `google_sign_in`, and `sign_in_with_apple` so that your application code never imports them directly. All sign-ins and token refreshes go through `AuthService` and `FirebaseAuthProvider`.
3. **Omitting a `SessionPort` with `zuraffa_auth_firebase`**: Unlike the native mobile/desktop adapters (which bundle `AndroidSecureSessionStore`, `IosKeychainSessionStore`, and `MacosKeychainSessionStore`), `zuraffa_auth_firebase` focuses purely on authentication and credential streaming. You must provide a `SessionPort` (such as `FileSessionStore` from `zuraffa_session` or a platform secure store) to `AuthService` if you want sessions to survive app restarts.

Sources: [zuraffa_auth_android/pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L10-L14), [zuraffa_auth_firebase/README.md](packages/zuraffa_auth_firebase/README.md#L3-L13), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L216)

## Where to Go Next
Now that you have chosen the packages for your target platforms, follow this logical progression in the catalog:
1. **[Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract)** — Learn how `registerAuthDependencies` and the per-adapter `register*AuthDependencies` functions wire providers and session stores onto `GetIt`.
2. **[Fresh-Clone Setup and the Fleet Override Strip](3-fresh-clone-setup-and-the-fleet-override-strip)** — If you are working directly inside the monorepo, run `./scripts/strip_fleet_overrides.sh` before your first `pub get`.
3. **[Quick Start: First Sign-In, Restore, and Auto-Refresh](2-quick-start-first-sign-in-restore-and-auto-refresh)** — Put your selected packages to work with a complete first sign-in flow.
4. **[Architecture Overview: Pure-Dart Port, Pluggable Providers, Platform Adapters](8-architecture-overview-pure-dart-port-pluggable-providers-platform-adapters)** — Dive deeper into how the core port and federated adapters fit together architecturally.
5. **Platform-Specific Deep Dives**:
   - Android users: [Android Adapter: Credential-Manager Provider and Encrypted Session Store](15-android-adapter-credential-manager-provider-and-encrypted-session-store)
   - iOS users: [iOS Adapter: Apple-Authorization Provider and Keychain Accessibility Policy](16-ios-adapter-apple-authorization-provider-and-keychain-accessibility-policy)
   - macOS users: [macOS Adapter: Local Authorization and Partition-Scoped Data-Protection Keychain](17-macos-adapter-local-authorization-and-partition-scoped-data-protection-keychain)
   - Firebase users: [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) and [Real-Project Firebase Setup and the Zero-Plugin-Import Guarantee](23-real-project-firebase-setup-and-the-zero-plugin-import-guarantee)