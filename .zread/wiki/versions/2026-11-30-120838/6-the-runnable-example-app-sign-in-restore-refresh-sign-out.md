The `zuraffa_auth` example app (`packages/zuraffa_auth/example`) is a self-contained Flutter application that demonstrates every core authentication operation in `zuraffa_auth`—**sign-in**, **session restoration across app restarts**, **session inspection**, **token refresh**, and **best-effort sign-out**—alongside verbatim typed error reporting. Designed as executable documentation for developers evaluating or integrating the package, the app runs on **Android, iOS, and macOS** using a working in-memory identity provider (`DemoAuthProvider`) paired with a real disk-persistent session store (`FileSessionStore`). Because it uses `zuraffa_auth`'s pure-Dart core without importing any native platform plugins or Firebase plugins, you can launch and test the entire authentication lifecycle immediately on any supported device or simulator.
Sources: [README.md](packages/zuraffa_auth/example/README.md#L1-L6), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L1-L10)

## Project Structure and Dependencies

Before running the application, it helps to see how the example project is organized on disk and which packages it pulls into its dependency graph. The Dart source code and widget test live under `lib/` and `test/`, while standard Flutter native scaffolds for `android/`, `ios/`, and `macos/` sit alongside them.

```text
packages/zuraffa_auth/example/
├── lib/
│   └── main.dart                 # Entry point, DemoAuthProvider, and AuthPage UI
├── test/
│   └── widget_test.dart          # End-to-end widget test of the full auth flow
├── android/                      # Android runner scaffold (MainActivity.kt, build.gradle.kts)
├── ios/                          # iOS runner scaffold (AppDelegate.swift, SceneDelegate.swift)
├── macos/                        # macOS runner scaffold (AppDelegate.swift, entitlements)
├── pubspec.yaml                  # Flutter & Dart dependencies
└── README.md                     # Quick operation & verification guide
```

The example's `pubspec.yaml` declares minimal dependencies: `flutter` for the Material UI toolkit, `get_it` for service location, `zuraffa_session` for the `SessionPort` and `FileSessionStore` implementations, and `zuraffa_auth` linked directly via the local relative path (`path: ../`). Because `zuraffa_auth` is a pure-Dart package, the example app does not need any native plugin registrations in `MainActivity.kt`, `AppDelegate.swift`, or `GeneratedPluginRegistrant.swift` to run its authentication flows.
Sources: [pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L1-L28), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L12-L19)

| Dependency | Version / Source in `pubspec.yaml` | Role in the Example App |
| --- | --- | --- |
| `flutter` (`sdk: flutter`) | Flutter SDK | Provides `MaterialApp`, `Scaffold`, `TextField`, `Card`, and UI state management |
| `get_it` | `^9.3.0` | Service locator used by `registerAuthDependencies` to register `AuthService` as a lazy singleton |
| `zuraffa_auth` | `path: ../` | App-facing authentication package providing `AuthService`, `AuthProvider`, and domain entities |
| `zuraffa_session` | `^7.6.1` | Provides `SessionPort` and `FileSessionStore` so sessions persist to disk across app restarts |
| `flutter_test` (`sdk: flutter`) | Flutter SDK (`dev_dependencies`) | Runs `widget_test.dart` to verify the sign-in, refresh, and sign-out widget flow |
| `xml` (`dependency_overrides`) | `7.1.0` | Fleet-wide override pinning `xml` so transitive graphs resolve cleanly |

Sources: [pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L9-L28), [widget_test.dart](packages/zuraffa_auth/example/test/widget_test.dart#L5-L10)

## Running the App and Verifying Persistence

Getting the example app running from a fresh repository clone takes just three commands in your terminal from the repository root. First, strip the local sibling `dependency_overrides` if you are not on the maintainer setup, then fetch Flutter packages inside `packages/zuraffa_auth/example` and launch the app on an available Android emulator, iOS simulator, or macOS desktop target.

```sh
# 1. Strip local maintainer overrides (if needed on a fresh clone)
./scripts/strip_fleet_overrides.sh

# 2. Fetch dependencies for the example app
(cd packages/zuraffa_auth/example && flutter pub get)

# 3. Launch the app on Android, iOS, or macOS
(cd packages/zuraffa_auth/example && flutter run)
```

On **iOS and macOS**, the example app avoids pulling in `path_provider` (which would require an Objective-C native-assets build hook) by reading the process sandbox root directly from the `HOME` environment variable: `Directory(Platform.environment['HOME'] ?? '.')`. Both the macOS debug and release entitlements (`DebugProfile.entitlements` and `Release.entitlements`) enable `com.apple.security.app-sandbox`, ensuring that `FileSessionStore(home)` writes session files inside the sandboxed container. Once you sign in with `ada@example.dev` and `password`, you can **stop and restart the app** (`flutter run` hot restart or full process kill and relaunch); on startup, `AuthPage.initState()` automatically calls `restore()` and brings your session back from disk.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34), [DebugProfile.entitlements](packages/zuraffa_auth/example/macos/Runner/DebugProfile.entitlements#L1-L12), [Release.entitlements](packages/zuraffa_auth/example/macos/Runner/Release.entitlements#L1-L9), [README.md](README.md#L59-L76)

## Architecture and End-to-End Flow

The diagram below illustrates how the example app wires its dependencies in `main()`, resolves `AuthService` inside `AuthPage`, and transitions between the **Signed-Out** and **Signed-In** UI states as the user interacts with each button. In beginner terms, `main()` acts as the **composition root** (assembling the provider and storage), `AuthService` acts as the **orchestrator** (applying business rules and persistence), and `AuthPage` acts as the **view/controller** (calling `AuthService` methods and updating the screen based on the returned `AuthSession` or caught `AuthException`).

```mermaid
flowchart TD
    Start([App Launch: main]) --> InitBinding[WidgetsFlutterBinding.ensureInitialized]
    InitBinding --> HomeDir[Resolve Sandbox HOME Directory]
    HomeDir --> Register[registerAuthDependencies GetIt.instance]
    Register --> Provider[DemoAuthProvider id='demo']
    Register --> Store[FileSessionStore home]
    Register --> RunApp[runApp ZuraffaAuthExampleApp]

    RunApp --> InitState[AuthPage.initState]
    InitState --> RestoreCall[auth.restore]

    RestoreCall -->|Session found on disk| SessionView[Render Session Card + Action Buttons]
    RestoreCall -->|No session on disk| SignInView[Render Sign-In Form + Restore Button]

    SignInView -->|Tap signIn| SignInCall[auth.signIn 'demo', AuthCredentials]
    SignInCall -->|secret == 'password'| Persist[Persist to FileSessionStore]
    Persist --> SessionView
    SignInCall -->|secret != 'password'| ErrBanner[Render Error Banner: invalid_credentials]

    SessionView -->|Tap refreshNow| RefreshCall[auth.refreshNow]
    RefreshCall -->|Rotate Access Token| Persist
    Persist --> SessionView

    SessionView -->|Tap restore| RestoreCall

    SessionView -->|Tap signOut| SignOutCall[auth.signOut]
    SignOutCall -->|Revoke best-effort + delete session| SignInView
```

Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L111-L170), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L178-L286)

## The Composition Root and `DemoAuthProvider`

In `main()`, the example initializes Flutter bindings, determines the writable sandbox directory (`HOME`), and calls `registerAuthDependencies(GetIt.instance, ...)`. `registerAuthDependencies` registers an `AuthService` as a lazy singleton on `GetIt`, injecting both `[DemoAuthProvider()]` and `FileSessionStore(home)`. `ZuraffaAuthExampleApp` then passes `GetIt.instance<AuthService>()` down to `AuthPage`, which also supports an optional `initialService` parameter so widget tests can inject a test `AuthService` without touching `GetIt`.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L87-L123), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216)

To make the example runnable without external servers or API keys, `DemoAuthProvider` implements the `AuthProvider` interface with deterministic local behavior. It identifies itself as `'demo'` with `AuthProviderKind.password`, tracks an internal counter `_issued`, and implements the three required `AuthProvider` methods so you can observe real token issuance and rotation in the UI.

| `AuthProvider` Member | Implementation in `DemoAuthProvider` | What You Observe in the UI |
| --- | --- | --- |
| `id` | Returns `'demo'` | Passed as `providerId` to `auth.signIn('demo', ...)` |
| `kind` | Returns `AuthProviderKind.password` | Displayed on the session card as `provider: AuthProviderKind.password` |
| `signIn(credentials)` | Throws `AuthException.invalidCredentials('demo')` if `credentials.secret != 'password'`; otherwise increments `_issued` and returns an `AuthResult` with `demo-access-$_issued` and `demo-refresh-$_issued` (1-hour expiry) | Valid credentials render the Session Card; invalid credentials display `invalid_credentials: demo rejected the credentials.` in the error banner |
| `refresh(token)` | Throws `AuthException.refreshFailed('demo')` if `refreshToken == null`; otherwise increments `_issued` and returns a new `AuthToken` with rotated `demo-access-$_issued` while keeping `token.refreshToken` | Tapping `refreshNow` visibly changes `access token` from `demo-access-1` to `demo-access-2` |
| `signOut(token)` | Empty `async {}` no-op | `AuthService.signOut()` clears the persisted session and returns the UI to the sign-in form |

Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L36-L85), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L4-L63)

## The Five Core Operations in the UI

`AuthPage` is a `StatefulWidget` (`_AuthPageState`) that holds `_session` (`AuthSession?`) and `_error` (`String?`) and conditionally renders two layouts: the **Signed-Out View** (`session == null`, containing the sign-in card and restore card) and the **Signed-In View** (`session != null`, containing the session details card and action button row). Every button handler follows the same clean pattern: clear any prior error (`setState(() => _error = null)`), `await` the corresponding `AuthService` method, update `_session`, and catch `AuthException` to format `'${error.code}: ${error.message}'` into the error banner (`Key('error-banner')`).

### 1. Automatic Restore on App Start (`restore()`)
When `AuthPage` initializes (`initState`), it immediately invokes `_restore()`, which calls `await _auth.restore()`. Under the hood, `AuthService.restore()` reads the `'auth'` portable session from `FileSessionStore` and decodes its `'authJson'` entry into an `AuthSession` (or returns `null` if no session is stored). There is also a **restore** button (`Key('restore')`) available in both the signed-out and signed-in views so you can manually re-read the persisted session from disk at any time.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L118-L133), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L227-L237), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L269-L273), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L86)

### 2. Signing In (`signIn(providerId, credentials)`)
The sign-in card (`Key('field-identifier')` and `Key('field-secret')`) is pre-populated with `ada@example.dev` and `password`. Tapping the **signIn** button (`Key('sign-in')`) invokes `_signIn()`, which calls:
```dart
final session = await _auth.signIn(
  'demo',
  AuthCredentials(
    identifier: _identifier.text.trim(),
    secret: _secret.text,
  ),
);
```
If `_secret.text` is anything other than `'password'`, `DemoAuthProvider.signIn` throws `AuthException.invalidCredentials('demo')`, which is caught and displayed verbatim in the red error banner at the top of the screen without persisting any session. If the credentials match, `AuthService` constructs the `AuthSession` and persists it to `FileSessionStore` before updating `_session`.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L135-L149), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L194-L226), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L68)

### 3. Inspecting the Session Card (`currentSession()` & Entities)
Once signed in, the **session card** (`Key('session-card')`) displays the exact fields of the generated `AuthSession` object returned by `AuthService`. This gives beginners a concrete view of how `AuthResult` from a provider is mapped into the canonical domain entities (`AuthIdentity` and `AuthToken`):

| Field Displayed on Session Card | Source Entity & Field | Example Value (for `ada@example.dev`) |
| --- | --- | --- |
| `subject` | `session.identity.subject` (`AuthIdentity.subject`) | `ada@example.dev` |
| `displayName` | `session.identity.displayName` (`AuthIdentity.displayName`) | `ada@example.dev` |
| `email` | `session.identity.email` (`AuthIdentity.email`, shown if non-null) | `ada@example.dev` |
| `provider` | `session.identity.provider` (`AuthIdentity.provider`, `AuthProviderKind`) | `AuthProviderKind.password` |
| `access token` | `session.token.accessToken` (`AuthToken.accessToken`) | `demo-access-1` |
| `expires` | `DateTime.fromMillisecondsSinceEpoch(session.token.expiresAt ?? 0)` | Timestamp 1 hour into the future |

Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L239-L260), [auth_identity.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_identity/auth_identity.dart#L10-L18), [auth_token.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.dart#L9-L17)

### 4. Refreshing the Access Token (`refreshNow()`)
While signed in, tapping **refreshNow** (`Key('refresh-now')`) calls `await _auth.refreshNow()`. `AuthService` loads the current session, delegates `provider.refresh(session.token)` to `DemoAuthProvider`, increments `_issued`, updates `session.updatedAt`, and persists the refreshed session back to `FileSessionStore`. In the UI, you immediately see the `access token` line change from `demo-access-1` to `demo-access-2` (or higher), while the session's `createdAt` timestamp remains unchanged.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L151-L159), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L264-L268), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L101-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L141-L149)

### 5. Signing Out (`signOut()`)
Tapping **signOut** (`Key('sign-out')`) calls `await _auth.signOut()` and sets `_session = null`. `AuthService.signOut()` loads the persisted session, attempts `provider.signOut(session.token)` (swallowing any errors best-effort), and deletes the session record from `FileSessionStore`. The UI switches back to the sign-in form, and restarting the app at this point will show the signed-out screen because nothing remains in persistent storage.
Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L161-L169), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L274-L279), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L70-L80)

### Typed Error Banner Summary

All four handler methods (`_restore`, `_signIn`, `_refreshNow`, `_signOut`) catch `AuthException` and render `error.code: error.message` inside the error banner card (`Key('error-banner')`). The table below maps each error code defined in `AuthException` to how you can trigger or encounter it in the example flow.

| `AuthException` Factory | Error Code (`error.code`) | How It Manifests in the Example App |
| --- | --- | --- |
| `AuthException.invalidCredentials(id)` | `invalid_credentials` | Entering any secret other than `'password'` in the sign-in form and tapping `signIn` |
| `AuthException.unknownProvider(id)` | `unknown_provider` | Calling `signIn` or refreshing a session with an unregistered provider ID |
| `AuthException.notSignedIn()` | `not_signed_in` | Calling `refreshNow()` when no active session exists |
| `AuthException.refreshFailed(id)` | `refresh_failed` | Provider rejecting a refresh token when `refreshToken == null` |

Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L125-L168), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L186-L193), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120)

## Executable Documentation via Widget Testing

Rather than relying solely on manual clicking, the example ships with a widget test (`packages/zuraffa_auth/example/test/widget_test.dart`) that serves as **executable documentation** for the entire sign-in → session card → refresh → sign-out cycle. The test injects a custom `AuthService` into `ZuraffaAuthExampleApp(initialService: auth)` backed by `_InMemorySessionsForTest` (a lightweight `SessionPort` implementation using a `Map<String, PortableSession>`), and drives the exact `Key`-identified widgets on screen:

1. Enters `'nope'` into `Key('field-secret')`, taps `Key('sign-in')`, and asserts that `Key('error-banner')` displays `'invalid_credentials'`.
2. Enters `'password'` into `Key('field-secret')`, taps `Key('sign-in')`, and asserts that `Key('session-card')` appears with `'ada@example.dev'`.
3. Captures the active `accessToken` via `auth.currentSession()`, taps `Key('refresh-now')`, and asserts that the new `accessToken` is different (`isNot(before)`).
4. Taps `Key('sign-out')` and asserts that the UI returns to `Key('sign-in')`.

You can execute this test suite directly from `packages/zuraffa_auth/example` by running `flutter test`.
Sources: [widget_test.dart](packages/zuraffa_auth/example/test/widget_test.dart#L1-L59), [README.md](packages/zuraffa_auth/example/README.md#L22-L31)

## Next Steps in the Documentation

Now that you have seen the runnable example app exercise sign-in, restore, refresh, and sign-out end to end, you can follow this reading path to deepen your understanding or connect the example to a real backend:

- **Understand the big picture**: Read [What zuraffa_auth Solves and Why It Exists](1-what-zuraffa_auth-solves-and-why-it-exists) and [Choosing a Package: The Federated Family and Platform Support Matrix](3-choosing-a-package-the-federated-family-and-platform-support-matrix) to see how `zuraffa_auth_example` relates to the native platform adapters.
- **Build your own integration**: Follow [Quick Start: Dependencies, Override Stripping, and First Sign-In](2-quick-start-dependencies-override-stripping-and-first-sign-in) to replace `DemoAuthProvider` with a real provider or platform adapter.
- **Explore the core mechanics behind the demo**:
  - [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures)
  - [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out)
  - [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry)
  - [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow)
  - [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract)
- **Verify changes locally**: See [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) and [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).