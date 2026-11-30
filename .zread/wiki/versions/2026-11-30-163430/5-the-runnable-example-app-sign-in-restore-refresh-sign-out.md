The `zuraffa_auth` package ships a **complete, runnable Flutter application** under `packages/zuraffa_auth/example` that exercises every plugin operation end to end on Android, iOS, and macOS. Rather than describing the API in the abstract, this example wires a real `AuthService` to a persistent session store, drives it through a small UI, and backs the whole flow with a widget test that doubles as executable documentation. This page walks a beginner through what the app does, how it is composed, and how each button maps to a service call — so you can run it, read it, and then adapt it. Sources: [README.md](packages/zuraffa_auth/example/README.md#L1-L20)

## What the Example Demonstrates

The application is a single screen that flips between two visual states: a **sign-in form** when there is no session, and a **session card** with action buttons once a session exists. Every plugin operation has a dedicated control, and any failure is surfaced verbatim in an error banner. The table below is the contract the app fulfills — it mirrors the mapping documented in the example's own README. Sources: [README.md](packages/zuraffa_auth/example/README.md#L7-L14)

| Plugin operation | Where in the app | What you observe |
| --- | --- | --- |
| `signIn(providerId, credentials)` | The sign-in card (provider `demo`) | Secret `password` signs in; anything else triggers `invalid_credentials` |
| `restore()` | The restore row + automatic call on app start | The persisted session reappears, surviving an app restart |
| `currentSession()` / token expiry | The session card | Identity, provider, access token, and expiry are displayed |
| `refreshNow()` | The `refreshNow` button | The access token visibly rotates to a new value |
| `signOut()` | The `signOut` button | Session is cleared and the form returns |
| `AuthException` | The error banner | Codes like `invalid_credentials`, `unknown_provider`, `not_signed_in`, `refresh_failed` |

The `demo` provider is a deliberate stand-in — a **simulator** that behaves like a real identity provider without any network or platform dependency. This keeps the example runnable with a single `flutter run` while still exercising the full service lifecycle. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L36-L85)

## Project Structure of the Example

The example is a standard Flutter application scaffold. Only three files carry the teaching weight; the `android`, `ios`, and `macos` folders are the platform runners that make the same Dart code run on three operating systems. Sources: [pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L1-L23)

```
packages/zuraffa_auth/example/
├── lib/
│   └── main.dart          # composition root + DemoAuthProvider + UI
├── test/
│   └── widget_test.dart   # executable documentation of the full flow
├── pubspec.yaml           # depends on zuraffa_auth (path) + zuraffa_session
├── README.md              # operation-to-UI mapping + run instructions
├── android/  ios/  macos/  # platform runners (same Dart, three OSes)
```

The dependency graph is intentionally minimal: the app depends on the local `zuraffa_auth` package via a `path` dependency, on `get_it` for service location, and on `zuraffa_session` for the persistent store. The `sdk` constraint (`^3.13.2`) and the pinned `xml` override keep the graph resolvable offline. Sources: [pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L9-L28)

## The Composition Root: Wiring the Stack in `main()`

Everything begins in `main()`. After initializing the Flutter binding, the app computes a home directory, registers the auth stack onto `get_it`, and launches the widget tree with the resolved `AuthService` injected. This is the **composition root** — the single place where concrete implementations are chosen and bound to the abstract service. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34)

```mermaid
flowchart TD
    A[main] --> B[WidgetsFlutterBinding.ensureInitialized]
    B --> C[home = HOME env or '.']
    C --> D[registerAuthDependencies GetIt.instance]
    D --> E[providers: DemoAuthProvider]
    D --> F[sessions: FileSessionStore home]
    E --> G[AuthService registered as lazy singleton]
    F --> G
    G --> H[runApp ZuraffaAuthExampleApp]
    H --> I[AuthPage reads GetIt.instance AuthService]
```

Two details matter for a beginner. First, the store is a **real, persistent** `FileSessionStore` rooted at the app sandbox — not an in-memory fake — which is why killing and relaunching the app restores the session. Second, `HOME` is used directly instead of `path_provider` to avoid dragging in a native-assets hook, a small but deliberate simplification. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L22-L30)

The registration helper itself is tiny: it binds `AuthService` as a lazy singleton, passing through the providers and the session store. Because it is lazy, the service is constructed the first time `GetIt.instance<AuthService>()` is read. Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L207-L216)

## The `DemoAuthProvider`: A Working Simulator

The provider is the seam the app plugs into. `DemoAuthProvider` implements the `AuthProvider` port with four members: an `id`, a `kind`, `signIn`, `refresh`, and `signOut`. Its behavior is intentionally simple but faithful to the port's contract. Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63)

| Member | Behavior in the demo | Port contract it satisfies |
| --- | --- | --- |
| `id` | Returns `'demo'` | Unique provider identifier used by `signIn('demo', …)` |
| `kind` | `AuthProviderKind.password` | Classifies the provider for the identity card |
| `signIn` | Accepts secret `password`; otherwise throws `invalidCredentials` | Returns an `AuthResult` or a typed failure |
| `refresh` | Rotates the access token, keeps the refresh token | Returns a fresh `AuthToken` or `refreshFailed` |
| `signOut` | No-op | Best-effort, never throws |

On a successful sign-in, the provider mints an `AuthResult` carrying an `AuthToken` (access token, refresh token, `Bearer` type, one-hour expiry) plus a subject, display name, and optional email derived from the identifier. The `refresh` method increments an internal counter so the access token visibly changes — which is exactly what the widget test asserts. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L46-L84)

## The Screen State Machine

The UI is a `StatefulWidget` whose single piece of state, `_session`, determines which of two layouts renders. Each button handler calls one `AuthService` method, stores the returned session (or `null`), and catches `AuthException` to populate the error banner. The diagram below traces the transitions a user drives. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L111-L169)

```mermaid
stateDiagram-v2
    [*] --> Restoring: initState calls _restore
    Restoring --> SignedOut: restore() returns null
    Restoring --> SignedIn: restore() returns a session
    SignedOut --> SignedIn: _signIn with secret 'password'
    SignedOut --> SignedOut: _signIn rejected (error banner)
    SignedIn --> SignedIn: _refreshNow rotates token
    SignedIn --> SignedOut: _signOut clears session
    SignedIn --> SignedIn: _restore re-reads session
```

The four handlers are deliberately uniform: clear the error, `await` one service call, `setState` with the result, and on `AuthException` write `'${error.code}: ${error.message}'` into `_error`. This uniformity is what makes the error banner truly verbatim — the code and message come straight from the typed exception. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L125-L169)

## The Four Panels, Mapped to Service Calls

When signed out, the app shows the sign-in card and a restore row; when signed in, it shows the session card and a `Wrap` of action buttons. The `Key` values on each widget are not decorative — they are the handles the widget test uses to drive the flow. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L194-L281)

| Panel / control | Widget key | Service call | Result shown |
| --- | --- | --- | --- |
| Identifier field | `field-identifier` | — | Prefilled `ada@example.dev` |
| Secret field | `field-secret` | — | Prefilled `password` (obscured) |
| Sign-in button | `sign-in` | `signIn('demo', credentials)` | Session card or error banner |
| Restore row/button | `restore` | `restore()` | Re-reads persisted session |
| Session card | `session-card` | `currentSession()` data | subject, displayName, email, provider, token, expiry |
| Refresh button | `refresh-now` | `refreshNow()` | Rotated access token |
| Sign-out button | `sign-out` | `signOut()` | Returns to sign-in form |
| Error banner | `error-banner` | — | `code: message` verbatim |

The session card reads its fields directly off the returned `AuthSession`: `session.identity.subject`, `displayName`, `email`, `provider.name`, `session.token.accessToken`, and the expiry converted from epoch milliseconds. These map one-to-one onto the generated entity fields. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L239-L260)

## Error Handling: The Verbatim Banner

The app never swallows or rewrites errors. Every handler wraps its call in `try / on AuthException`, and the banner renders the raw `code` and `message`. Because `AuthException` exposes stable machine-readable codes, the banner text is predictable and testable — the widget test asserts on the substring `invalid_credentials`. Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120)

| Code | Raised when | Where the demo triggers it |
| --- | --- | --- |
| `invalid_credentials` | Provider rejects the secret | Any secret other than `password` |
| `refresh_failed` | Refresh token rejected | `refresh` with a null refresh token |
| `unknown_provider` | No provider under the id | Sign-in with an unregistered id |
| `not_signed_in` | No session to refresh | `refreshNow()` while signed out |

## Running the App

The example is designed to run with two commands and no external services. Pick an Android, iOS, or macOS device; the same Dart code runs on all three. Sources: [README.md](packages/zuraffa_auth/example/README.md#L22-L27)

```sh
flutter pub get
flutter run            # pick an android / ios / macos device
```

To see persistence in action, sign in, then stop and relaunch the app: `restore()` runs automatically in `initState` and brings the session back through the real `FileSessionStore`. Sources: [main.dart](packages/zuraffa_auth/example/lib/main.dart#L118-L133)

## The Widget Test as Executable Documentation

The test file is the flow specification in code. It constructs an `AuthService` with the `DemoAuthProvider` and an in-memory `SessionPort`, injects it via `initialService`, and then drives the exact user journey: wrong secret shows the error banner, correct secret renders the session card, `refreshNow` changes the access token, and `signOut` returns to the sign-in form. Sources: [widget_test.dart](packages/zuraffa_auth/example/test/widget_test.dart#L11-L45)

```mermaid
flowchart LR
    A[enter wrong secret] --> B[tap sign-in]
    B --> C[error-banner visible]
    C --> D[enter 'password']
    D --> E[tap sign-in]
    E --> F[session-card visible]
    F --> G[tap refresh-now]
    G --> H[access token changed]
    H --> I[tap sign-out]
    I --> J[sign-in form back]
```

The test's `_InMemorySessionsForTest` implements the `SessionPort` interface with a plain map, which keeps the test hermetic while still exercising the real `AuthService` persistence path. This separation — real service, fake store — is the pattern that makes the test both fast and faithful. Sources: [widget_test.dart](packages/zuraffa_auth/example/test/widget_test.dart#L48-L58)

## Swapping the Simulator for a Real Provider

The README is explicit that the `demo` provider is a placeholder for the template's in-memory seam. To perform live sign-in, you replace it with the federated packages (`zuraffa_auth_android` / `_ios` / `_macos`), each of which registers real platform credential providers and secure stores through its own `register*AuthDependencies` call. The composition root in `main()` is the single place you would change. Sources: [README.md](packages/zuraffa_auth/example/README.md#L16-L20)

## Where to Go Next

Having run and read the example, follow the catalog to deepen each layer of understanding:

- To understand the contracts the demo satisfies, read [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures).
- To see how sign-in, restore, the refresh window, and best-effort sign-out work internally, read [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out).
- To learn why the session survives a restart, read [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry).
- To wire real platform sign-in instead of the simulator, read [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract) and [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix).