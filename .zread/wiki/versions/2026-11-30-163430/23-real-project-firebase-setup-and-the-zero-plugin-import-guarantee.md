Integrating Firebase Authentication into a production Flutter application typically forces application code to import `firebase_auth`, `google_sign_in`, and `sign_in_with_apple` directly, coupling business logic and view models to third-party plugin APIs and making unit testing dependent on platform channels. The `zuraffa_auth` federated family eliminates this coupling through a strict architectural boundary: **the Zero-Plugin-Import Guarantee**. In this design, `zuraffa_auth` and `zuraffa_auth_platform` remain 100% pure Dart packages with zero knowledge of Firebase, while `zuraffa_auth_firebase` encapsulates all native and Flutter plugin interactions inside a single gateway file. This page details the step-by-step prerequisites for configuring a real Firebase project across mobile and desktop targets, demonstrates how to wire the configured environment into `AuthService`, and explains the structural and test-enforced mechanisms that prevent Firebase plugin types from ever leaking into consuming application code.
Sources: [README.md](README.md#L43-L57), [pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L1-L20), [spec.md](specs/007-firebase-auth-provider/spec.md#L23-L27)

## The Zero-Plugin-Import Guarantee: Dependency Containment Across the Family

The Zero-Plugin-Import Guarantee rests on a clean separation between the **pure-Dart application core** and the **federated platform adapter**. In the monorepo, `zuraffa_auth` runs on the Dart VM without `flutter` in its environment and declares only pure-Dart dependencies (`json_annotation`, `zorphy_annotation`, `zuraffa`, and `zuraffa_session`). Similarly, `zuraffa_auth_platform` depends solely on `zuraffa` and `zuraffa_auth`. Neither package declares or imports `firebase_auth`, `google_sign_in`, `sign_in_with_apple`, or `firebase_core`. Instead, `zuraffa_auth` defines the `FirebaseAuthProvider`, `FirebaseAuthGateway`, `FirebaseSignInMethod`, and `FirebaseAuthException` abstractions in pure Dart, and `zuraffa_auth_firebase` re-exports those port types alongside its channel and composition-root helpers.
Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L1-L20), [pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L1-L20), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29)

While `packages/zuraffa_auth_firebase/pubspec.yaml` declares `firebase_auth: ^6.7.0`, `google_sign_in: ^7.2.0`, and `sign_in_with_apple: ^8.2.0` as package dependencies so that pub resolution pulls them transitively, **zero plugin types are re-exported** by `packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart`. Within `lib/`, only one file—`src/firebase_plugins_gateway.dart`—imports the three Firebase plugins (with `firebase_auth` aliased as `fb`). All other files in the adapter (`firebase_auth_channel.dart` and `register.dart`) communicate exclusively over the `FirebaseAuthGateway` interface (`call` and `events`) and standard Dart `Map<String, Object?>` / `Stream<Object?>` payloads. Consequently, an application that imports `package:zuraffa_auth_firebase/zuraffa_auth_firebase.dart` gains access only to the port contracts and wiring functions, never to `fb.User`, `GoogleSignIn`, or `SignInWithApple`.
Sources: [pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L10-L20), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L1-L30), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L1-L20)

The following diagram illustrates the dependency containment boundary from the consuming application down to the isolated plugin gateway:

```mermaid
flowchart TD
    subgraph App["Consuming Application (Zero Plugin Imports)"]
        UI["App / Storefront Token Exchange"]
        Reg["registerFirebaseAuthDependencies<br/>+ registerAuthDependencies"]
        AS["AuthService & CredentialStreamProvider"]
        UI --> AS
        Reg --> AS
    end

    subgraph Core["Pure-Dart Packages (No Flutter / No Firebase Plugins)"]
        FP["FirebaseAuthProvider<br/>(zuraffa_auth)"]
        SEAM["FirebaseAuthGateway Interface<br/>(call / events)"]
        FP --> SEAM
    end

    subgraph Adapter["Federated Adapter (zuraffa_auth_firebase)"]
        CH["FirebaseAuthChannel<br/>(Envelope, Timeout, Taxonomy)"]
        PG["FirebasePluginsGateway<br/>(Sole Plugin Import Site)"]
        CH -->|invoke / listen| PG
    end

    AS -->|signIn / refresh / signOut| FP
    SEAM -.->|wired via| CH
    PG -->|firebase_auth| FB["Firebase Auth"]
    PG -->|google_sign_in| GS["Google Sign-In 7.x"]
    PG -->|sign_in_with_apple| SIWA["Sign in with Apple 8.x"]
```

Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L12-L32), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L4-L26), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L6-L39)

### Package Structure and Export Boundary

The directory layout of `packages/zuraffa_auth_firebase` reflects this containment principle: pure-Dart provider logic resides in `packages/zuraffa_auth/lib/src/firebase/`, while Flutter plugin bindings are restricted to `packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart`.

```text
packages/
├── zuraffa_auth/                          # Pure Dart core (no Flutter, no Firebase plugins)
│   ├── lib/
│   │   └── src/firebase/
│   │       ├── firebase_auth_provider.dart    # AuthProvider + CredentialStreamProvider
│   │       ├── firebase_auth_gateway.dart     # Abstract seam + FirebaseSignInMethod
│   │       └── firebase_auth_exception.dart   # Typed failure entity
│   └── pubspec.yaml                         # Dependencies: zuraffa, zuraffa_session only
└── zuraffa_auth_firebase/                 # Federated Flutter adapter
    ├── lib/
    │   ├── zuraffa_auth_firebase.dart         # Re-exports port types + adapter wiring
    │   └── src/
    │       ├── firebase_auth_channel.dart     # Envelope & taxonomy (no plugin imports)
    │       ├── firebase_plugins_gateway.dart  # ONLY file importing Firebase plugins
    │       └── register.dart                  # DI composition root + _UnwiredFirebaseGateway
    └── pubspec.yaml                         # Declares firebase_auth, google_sign_in, sign_in_with_apple
```

Sources: [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29), [firebase_auth_gateway.dart](packages/zuraffa_auth/lib/src/firebase/firebase_auth_gateway.dart#L1-L31), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L1-L15)

| Symbol / Package | Source Package | Role in the Architecture | Exposed to Consuming App? |
| --- | --- | --- | --- |
| `FirebaseAuthProvider`, `FirebaseAuthGateway`, `FirebaseSignInMethod`, `FirebaseAuthException`, `CredentialStreamProvider` | `zuraffa_auth` (Pure Dart) | Port contracts, method dispatch enum, and typed domain failures | **Yes** (via `zuraffa_auth` and re-exported by `zuraffa_auth_firebase`) |
| `FirebaseAuthChannel` | `zuraffa_auth_firebase` | Shared `PlatformAuthEnvelope` wrapper, 30s timeout, and error taxonomy | **Yes** |
| `FirebasePluginsGateway` | `zuraffa_auth_firebase` | Plugin-wired implementation of `FirebaseAuthGateway` | **Yes** (as a wiring factory exposing `.channel`) |
| `registerFirebaseAuthDependencies` | `zuraffa_auth_firebase` | Lazy-singleton composition root registering the three method providers | **Yes** |
| `firebase_auth` (`fb.*`), `google_sign_in` (`GoogleSignIn`), `sign_in_with_apple` (`SignInWithApple`) | External Flutter plugins | Native platform authentication & token issuance | **No** (strictly internal to `firebase_plugins_gateway.dart`) |

Sources: [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L19-L29), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L21-L33)

## Real-Project Firebase and Native Platform Configuration

Before registering Firebase providers in a real application, four platform and Firebase Console prerequisites must be satisfied. Because `FirebasePluginsGateway` initializes `fb.FirebaseAuth.instance` and `GoogleSignIn.instance` in its constructor and requires an active Firebase application on its first request, `await Firebase.initializeApp()` must complete before `FirebasePluginsGateway()` is instantiated. If a consumer registers `registerFirebaseAuthDependencies` without passing a `gateway:` argument, the composition root substitutes an `_UnwiredFirebaseGateway` that throws a non-recoverable `FirebaseAuthException('channel_not_wired', ...)` on every invocation rather than crashing at startup.
Sources: [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L20-L33), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L54), [README.md](packages/zuraffa_auth_firebase/README.md#L85-L99)

The following flowchart depicts the required sequence from Firebase project creation through application composition-root registration:

```mermaid
flowchart TD
    Step1["1. Create Firebase Project & Drop Config Files<br/>(google-services.json / GoogleService-Info.plist)"]
    Step2["2. Configure Google Sign-In<br/>(SHA-1/SHA-256 Fingerprints + Reversed Client ID URL Scheme)"]
    Step3["3. Configure Apple Sign-In (iOS/macOS)<br/>(Enable Sign in with Apple Capability + Entitlement)"]
    Step4["4. Enable Anonymous Provider in Console<br/>(Authentication → Sign-in method)"]
    Init["Call await Firebase.initializeApp()"]
    Wire["Construct FirebasePluginsGateway().channel"]
    Reg["Call registerFirebaseAuthDependencies(getIt, gateway: ...)<br/>& registerAuthDependencies(getIt, ...)"]
    Run["Sign In & Auto-Refresh via AuthService"]

    Step1 --> Step2 --> Step3 --> Step4 --> Init --> Wire --> Reg --> Run
```

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L85-L104), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L17-L32)

### Configuration Requirements by Step and Platform

Each authentication method in Firebase requires specific console and native project settings to avoid runtime provider rejections. Note that with `google_sign_in: ^7.2.0`, `FirebasePluginsGateway` calls `GoogleSignIn.instance.authenticate()` directly without requiring a separate `GoogleSignIn.instance.initialize()` call in application startup code. For Apple sign-in, the gateway handles cryptographic nonce generation and SHA-256 hashing internally, requiring only that the iOS/macOS app IDs have "Sign in with Apple" enabled and the corresponding capability/entitlement added to the Xcode target.
Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L87-L98), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L100-L127)

| Setup Step | Scope / Platforms | Required Configuration Action | Architectural Implementation Detail |
| --- | --- | --- | --- |
| **1. Base Firebase Project** | Android, iOS, macOS, Web | Create a Firebase project, add platform config files (`google-services.json` for Android; `GoogleService-Info.plist` for iOS/macOS), and `await Firebase.initializeApp()` prior to gateway construction. | `FirebasePluginsGateway` reads `fb.FirebaseAuth.instance` at construction; premature calls surface as typed `channel_error`. |
| **2. Google Sign-In** | Android, iOS, macOS, Web | Configure release SHA-1 and SHA-256 certificate fingerprints in the Firebase console and register the reversed client ID URL scheme on iOS/macOS. | Uses `GoogleSignIn.instance.authenticate()` directly (no separate init call needed in `google_sign_in` 7.x) and exchanges the Google ID token via `fb.GoogleAuthProvider.credential`. |
| **3. Sign in with Apple** | iOS, macOS | Enable "Sign in with Apple" for the App ID in Apple Developer / Firebase Console and include the Sign in with Apple entitlement in the Xcode target. | `FirebasePluginsGateway` generates a 32-char cryptographically secure raw nonce, passes its SHA-256 hex digest to `SignInWithApple.getAppleIDCredential`, and passes the raw nonce to `fb.OAuthProvider('apple.com')`. |
| **4. Anonymous Auth** | Android, iOS, macOS, Web | Enable the **Anonymous** sign-in provider in the Firebase Console under **Authentication → Sign-in method**. | Dispatches to `fb.FirebaseAuth.signInAnonymously()` when `FirebaseSignInMethod.anonymous` is invoked. |

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L85-L104), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L40-L51), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L100-L127)

## Wiring a Configured Firebase Project into `AuthService`

Once `Firebase.initializeApp()` has resolved and the native/console settings are in place, connecting `zuraffa_auth_firebase` to the application's dependency injection container takes two registration calls. Passing `FirebasePluginsGateway().channel` to `registerFirebaseAuthDependencies` wraps the plugin gateway in `FirebaseAuthChannel`, which applies the 30-second timeout policy and normalizes error payloads into typed `FirebaseAuthException` or `AuthException` instances. `registerFirebaseAuthDependencies` then registers three `FirebaseAuthProvider` instances sharing that single gateway: `firebase-anonymous` (`AuthProviderKind.anonymous`), `firebase-google` (`AuthProviderKind.oauth`), and `firebase-apple` (`AuthProviderKind.oauth`).
Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L15-L28), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L16-L33), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L20-L39)

```dart
// 1. Initialize Firebase before constructing FirebasePluginsGateway
await Firebase.initializeApp();

// 2. Register the Firebase adapter's three method instances over the channel
registerFirebaseAuthDependencies(
  getIt,
  gateway: FirebasePluginsGateway().channel,
);

// 3. Register the root AuthService over the registered List<AuthProvider>
registerAuthDependencies(getIt, providers: getIt<List<AuthProvider>>());

// 4. Sign in and restore sessions without importing any Firebase plugin types
final auth = getIt<AuthService>();
await auth.signIn(
  'firebase-google',
  const AuthCredentials(identifier: '', secret: ''),
);
final session = await auth.restore(); // resolves persisted identity on relaunch
```

Sources: [README.md](packages/zuraffa_auth_firebase/README.md#L15-L28), [zuraffa_auth_firebase.dart](packages/zuraffa_auth_firebase/lib/zuraffa_auth_firebase.dart#L6-L16), [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L9-L15)

### CI and TDD Verification of the Containment Boundary

The Zero-Plugin-Import Guarantee is actively verified by the repository's CI matrix and TDD suites. In `.github/workflows/test.yml`, `zuraffa_auth` and `zuraffa_auth_platform` execute under the standard `dart` runner (`dart pub get --no-example`, `dart analyze --fatal-infos lib test`, `dart test -j 2`), which would immediately fail if any Flutter or Firebase plugin dependency were introduced. Meanwhile, `zuraffa_auth_firebase` runs through the `flutter` lane (`flutter pub get`, `flutter analyze --fatal-infos`, `flutter test --concurrency=2`) where `firebase_auth_channel_test.dart` exercises `FirebasePluginsGateway.protocolCode` and `registerFirebaseAuthDependencies` entirely offline without a live Firebase project. As documented in the TDD verification record for spec `007-firebase-auth-provider`, all 16 federated adapter tests and 16 core provider tests pass without connecting to Firebase servers.
Sources: [test.yml](.github/workflows/test.yml#L31-L50), [test.yml](.github/workflows/test.yml#L75-L100), [verification.md](specs/007-firebase-auth-provider/tdd/verification.md#L26-L56)

## Troubleshooting and Diagnostic Matrix

Because plugin failures never escape as raw third-party exceptions, misconfigurations and lifecycle mistakes surface through predictable, typed error codes generated by `_UnwiredFirebaseGateway`, `FirebasePluginsGateway.protocolCode`, and `FirebaseAuthChannel`. `FirebaseAuthChannel` classifies `user_cancelled`, `network_request_failed`, and `too_many_requests` (as well as `timeout`) with `recoverable: true`, maps `no_credentials` to the port-level `AuthException('invalid_credentials', ...)`, and preserves all other provider-specific Firebase codes verbatim with `recoverable: false`.
Sources: [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L11-L18), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L83-L95), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L70-L96)

| Observed Symptom | Typed Error Code (`code`) | Recoverable | Root Cause | Resolution |
| --- | --- | --- | --- | --- |
| Every provider call fails immediately with `channel_not_wired` | `channel_not_wired` | `false` | `registerFirebaseAuthDependencies` called without `gateway:` | Pass `gateway: FirebasePluginsGateway().channel` after `Firebase.initializeApp()`. |
| First call fails with `channel_error` or `provider_error` | `channel_error` / `provider_error` | `false` | `FirebasePluginsGateway` constructed or invoked before `await Firebase.initializeApp()` completed. | Await `Firebase.initializeApp()` during app bootstrap before DI registration. |
| `signInWithGoogle` rejected with a provider-specific code (e.g., `10` / `sign_in_failed`) | Preserved verbatim (e.g., `10`) | `false` | Missing SHA-1/SHA-256 fingerprints in Firebase Console or missing reversed client ID URL scheme. | Complete Step 2 of the Real-Project Setup checklist. |
| `signInWithApple` rejected with `invalid-credential` or `canceled` | `invalid-credential` (`false`) or `user_cancelled` (`true`) | Varies | Missing Apple capability/entitlement, or user dismissed the Apple sheet. | Enable Sign in with Apple capability (Step 3); treat `user_cancelled` as expected. |
| `signInAnonymously` rejected with `operation-not-allowed` | `operation-not-allowed` | `false` | Anonymous authentication provider is disabled in Firebase Console. | Enable Anonymous under **Authentication → Sign-in method** (Step 4). |
| Token refresh fails when no user is signed in | `invalid_credentials` (`AuthException`) | `false` | `FirebasePluginsGateway._refreshToken` saw `auth.currentUser == null` (`no_credentials`). | Trigger sign-in or sign out the stale local session. |

Sources: [register.dart](packages/zuraffa_auth_firebase/lib/src/register.dart#L37-L54), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L74-L96), [firebase_plugins_gateway.dart](packages/zuraffa_auth_firebase/lib/src/firebase_plugins_gateway.dart#L129-L134), [firebase_auth_channel.dart](packages/zuraffa_auth_firebase/lib/src/firebase_auth_channel.dart#L86-L95)

## Next Steps in the Documentation Catalog

Having completed the setup and boundary analysis for `zuraffa_auth_firebase`, you can continue through the **Deep Dive** catalog to explore the underlying mechanics of the Firebase adapter and the spec-driven workflow that governs its evolution:

- **Gateway & Plugin Mechanics**: [The Gateway Seam: Request/Response Calls and Credential-Change Events](20-the-gateway-seam-request-response-calls-and-credential-change-events) and [Plugin-Wired Gateway: Nonce Generation and Protocol-Code Normalization](21-plugin-wired-gateway-nonce-generation-and-protocol-code-normalization).
- **Storefront Token Exchange**: [CredentialStreamProvider and the Storefront Token-Exchange Flow](22-credentialstreamprovider-and-the-storefront-token-exchange-flow).
- **Spec-Driven Development & Quality Gates**: [Spec Layout and the zuraffa-1.0 Document Grammar](24-spec-layout-and-the-zuraffa-1-0-document-grammar), [The TDD Extension Lifecycle: Test Lists, Cycle Logs, and Verification Records](26-the-tdd-extension-lifecycle-test-lists-cycle-logs-and-verification-records), and [Mono-Version Release Pipeline: Version Gates, Changelog Propagation, Publish Order](28-mono-version-release-pipeline-version-gates-changelog-propagation-publish-order).