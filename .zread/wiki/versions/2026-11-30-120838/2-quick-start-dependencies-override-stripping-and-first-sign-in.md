This page takes you from an empty project to a **working sign-in** in three moves: declare the right package dependencies, run the one-time override strip that makes a fresh clone resolve, and wire a minimal `AuthProvider` into `AuthService` to authenticate your first user. It is deliberately the shortest path that actually compiles and runs — the architectural reasoning behind each piece lives in the deeper pages linked at the end.

## The Three-Step Path at a Glance

Before touching code, hold the whole journey in mind. The zuraffa_auth family is a **monorepo of federated packages** sharing one version number; you install the app-facing package plus the adapters for the platforms you ship. Because the member `pubspec.yaml` files carry developer-only path overrides pointing at sibling checkouts that only exist on the maintainer's machine, a fresh clone must strip those stanzas once before any `pub get`. With dependencies resolved, the first sign-in is a three-object conversation: an `AuthProvider` that knows how to authenticate, an `AuthService` that orchestrates and persists, and a call to `signIn`.

```mermaid
flowchart TD
    A["Add dependencies<br/>zuraffa_auth + adapter(s)"] --> B["Strip fleet overrides<br/>./scripts/strip_fleet_overrides.sh"]
    B --> C["Resolve packages<br/>dart / flutter pub get"]
    C --> D["Implement AuthProvider<br/>signIn / refresh / signOut"]
    D --> E["Construct AuthService<br/>providers + session store"]
    E --> F["await auth.signIn(id, credentials)"]
    F --> G["AuthSession returned + persisted"]
```

Sources: [README.md](README.md#L36-L80), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L16)

## Step 1 — Declare Your Dependencies

The family ships **mono-version**: every member carries the same version number and in-family constraints move together on each release. You always depend on the app-facing `zuraffa_auth` package, then add the adapter (or adapters) matching the platforms you ship. The adapters are what inject the platform channel — without one, auth only runs on a pure-Dart host.

| Package | Role | Add it when… |
| --- | --- | --- |
| `zuraffa_auth` | App-facing core: `AuthService`, `AuthProvider` port, restore + auto-refresh | Always (the base dependency) |
| `zuraffa_auth_android` | Android adapter (Credential Manager provider + encrypted store) | You ship on Android |
| `zuraffa_auth_ios` | iOS adapter (Apple authorization + Keychain store) | You ship on iOS |
| `zuraffa_auth_macos` | macOS adapter (local authorization + Keychain store) | You ship on macOS |
| `zuraffa_auth_firebase` | Firebase adapter (anonymous/Google/Apple); pulls `firebase_auth`, `google_sign_in`, `sign_in_with_apple` | You use Firebase and never want to import those plugins directly |

A minimal `pubspec.yaml` dependency block therefore looks like this — the exact version must match the current mono version across the whole family:

```yaml
dependencies:
  zuraffa_auth: ^7.6.1
  # add the adapter(s) for the platforms you ship:
  zuraffa_auth_android: ^7.6.1
  zuraffa_auth_ios: ^7.6.1
  zuraffa_auth_macos: ^7.6.1
  # or, instead of the platform adapters, the Firebase adapter:
  # zuraffa_auth_firebase: ^7.6.1
```

Note that the app-facing package's own runtime dependencies are intentionally small — `json_annotation`, `zorphy_annotation`, and the two family siblings `zuraffa` and `zuraffa_session` — which is why it stays pure Dart and runs anywhere Dart does.

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L12-L16), [README.md](README.md#L36-L53), [zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L10-L20)

## Step 2 — Strip the Fleet Overrides (Fresh Clone / CI Only)

Here is the one piece of setup that surprises every newcomer. The member `pubspec.yaml` files contain a `dependency_overrides` block that redirects the family siblings to **paths outside this repository**:

```yaml
dependency_overrides:
  zuraffa:         path: ../../../zuraffa
  zuraffa_session: path: ../../../zuraffa_session
```

Those targets exist only where the fleet checkouts sit side by side on the maintainer's machine. The fleet tooling regenerates those blocks on every bump, so editing them by hand is not durable. On any machine **without** the siblings — a fresh clone or a CI runner — you strip exactly those two stanzas once, before `pub get`, `analyze`, `test`, or a publish dry-run:

```bash
./scripts/strip_fleet_overrides.sh
```

The script is deliberately surgical and **idempotent** — safe to run repeatedly, a no-op once the stanzas are gone. It removes only stanzas whose path climbs at least three levels (`../../../…`); the in-repo dev overrides (`path: ../zuraffa_auth`) and the fleet-wide `xml: 7.1.0` pin stay untouched, because the per-member package-hygiene tests pin them. If any out-of-repo path survives the strip, the script fails loudly rather than letting a broken graph through.

```mermaid
flowchart LR
    subgraph Before["Before strip (fresh clone)"]
        B1["zuraffa_auth/pubspec.yaml"] --> B2["override: zuraffa → ../../../zuraffa (missing)"]
        B1 --> B3["override: zuraffa_session → ../../../zuraffa_session (missing)"]
    end
    Before --> S["strip_fleet_overrides.sh"]
    S --> A1["out-of-repo stanzas removed"]
    S --> A2["in-repo overrides + xml pin kept"]
    A1 --> R["pub get resolves cleanly"]
```

After the strip, resolve packages with the right toolchain — plain `dart` for the pure-Dart members, `flutter` for the Firebase member and the example app:

```bash
# pure-Dart members:
(cd packages/zuraffa_auth && dart pub get --no-example)
# the Flutter member and the example app:
(cd packages/zuraffa_auth_firebase && flutter pub get)
(cd packages/zuraffa_auth/example && flutter pub get)
```

Sources: [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L62), [PUBLISH.md](PUBLISH.md#L32-L60), [README.md](README.md#L59-L80)

## Step 3 — Your First Sign-In

With packages resolved, a sign-in is a conversation between three objects. An **`AuthProvider`** is the pluggable identity backend — you implement it (or use a shipped adapter). An **`AuthService`** takes your providers plus a session store and orchestrates sign-in, persistence, and refresh. The `signIn` call hands credentials to the named provider and returns a persisted **`AuthSession`**.

```mermaid
sequenceDiagram
    participant App
    participant Auth as AuthService
    participant P as AuthProvider
    participant Store as SessionPort
    App->>Auth: signIn('demo', credentials)
    Auth->>P: signIn(credentials)
    P-->>Auth: AuthResult(token, subject, …)
    Auth->>Store: save(PortableSession authJson)
    Auth-->>App: AuthSession
```

The smallest working provider echoes the one the shipped example uses — secret `password` signs in, anything else is rejected with the package's typed `invalidCredentials` error, and `refresh` rotates the access token:

```dart
import 'package:zuraffa_auth/zuraffa_auth.dart';

class DemoAuthProvider implements AuthProvider {
  @override
  String get id => 'demo';

  @override
  AuthProviderKind get kind => AuthProviderKind.password;

  int _issued = 0;

  @override
  Future<AuthResult> signIn(AuthCredentials credentials) async {
    if (credentials.secret != 'password') {
      throw AuthException.invalidCredentials(id);
    }
    _issued++;
    return AuthResult(
      token: AuthToken(
        accessToken: 'demo-access-$_issued',
        refreshToken: 'demo-refresh-$_issued',
        tokenType: 'Bearer',
        expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
      ),
      subject: credentials.identifier,
      displayName: credentials.identifier,
    );
  }

  @override
  Future<void> signOut(AuthToken token) async {}

  @override
  Future<AuthToken> refresh(AuthToken token) async {
    if (token.refreshToken == null) {
      throw AuthException.refreshFailed(id);
    }
    _issued++;
    return AuthToken(
      accessToken: 'demo-access-$_issued',
      refreshToken: token.refreshToken,
      tokenType: 'Bearer',
      expiresAt: DateTime.now().millisecondsSinceEpoch + 3600000,
    );
  }
}
```

Construct the service and sign in. Passing a real `SessionPort` (for example a `FileSessionStore`) makes the session survive an app restart; omit it and the service falls back to an in-memory store that is signed-out-by-default:

```dart
final auth = AuthService(
  providers: [DemoAuthProvider()],
  sessions: FileSessionStore(storeDir), // omit for in-memory
);

final session = await auth.signIn(
  'demo',
  AuthCredentials(identifier: 'ada@example.dev', secret: 'password'),
);
// session.identity, session.token, session.createdAt are now populated
```

The example app wires exactly this through a `get_it` composition root — `registerAuthDependencies(GetIt.instance, providers: [DemoAuthProvider()], sessions: FileSessionStore(home))` — then reads the service back with `GetIt.instance<AuthService>()`. If you prefer the demo-free path, `AuthService(providers: [...], sessions: ...)` is the direct constructor and needs no DI at all.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L1-L120), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L43-L68), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L85)

## Troubleshooting Quick Reference

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `pub get` fails resolving `../../../zuraffa` | Out-of-repo overrides still present | Run `./scripts/strip_fleet_overrides.sh` |
| `AuthException(unknown_provider)` on sign-in | No provider registered under that id | Pass the provider into `AuthService(providers: [...])` and use its `id` |
| `AuthException(invalid_credentials)` | Provider rejected the secret | Check credentials against your provider's `signIn` logic |
| Session gone after restart | Default in-memory store used | Supply a persistent `SessionPort` such as `FileSessionStore` |
| Sign-in only works on a Dart host | No platform adapter added | Add `zuraffa_auth_android` / `_ios` / `_macos` for your target |

Sources: [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L44-L58), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L68), [example/README.md](packages/zuraffa_auth/example/README.md#L7-L20)

## Where to Go Next

You now have a signed-in session. Continue in this order to build understanding:

- [Choosing a Package: The Federated Family and Platform Support Matrix](3-choosing-a-package-the-federated-family-and-platform-support-matrix) — pick the exact adapter set for your platform matrix.
- [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](6-the-runnable-example-app-sign-in-restore-refresh-sign-out) — run the shipped demo end to end.
- [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures) — understand the contract you just implemented.
- [AuthService Lifecycle: Sign-In, Restore, Lazy Refresh Window, Best-Effort Sign-Out](8-authservice-lifecycle-sign-in-restore-lazy-refresh-window-best-effort-sign-out) — what happens after the first sign-in.
- [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) — verify your clone the way CI does.