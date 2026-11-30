This page takes you from a `pubspec.yaml` dependency to a **session that signs in, survives an app restart, and refreshes its own token** — in roughly forty lines of application code. The scope is deliberately narrow: one `AuthProvider` implementation, one `AuthService`, and the four calls that make up the whole authenticated lifecycle (`signIn`, `restore`, `currentSession`, `signOut`). Everything here runs on a **pure Dart host** — no platform adapter, no Firebase project, no native channel — because the app-facing package has no platform dependencies of its own and the persistence seam has a working in-memory default. Adapters and real backends are layered on later, once the flow you just built is understood.

Sources: [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L25), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L14-L50), [README.md](packages/zuraffa_auth/README.md#L14-L30)

## The Whole Journey in Four Calls

Before any code, hold the shape of the trip in mind. You register providers, construct the service, and then every screen in your app performs one of four operations. The key branching decision is inside `currentSession`: it compares the token's expiry against a **refresh window** and either returns the stored session untouched or delegates a refresh to the provider, persists the result, and returns that. That single conditional is the difference between a session library and a security liability, because it guarantees a caller never receives a token that is about to die.

```mermaid
flowchart TD
    A["AuthService(providers, sessions)"] --> B["signIn(providerId, credentials)"]
    B --> C["AuthSession returned + persisted"]
    C --> D{"app restarted?"}
    D -- yes --> E["restore()<br/>no refresh, raw read"]
    D -- no --> F["currentSession()"]
    E --> F
    F --> G{"now + window >= expiresAt ?"}
    G -- no --> H["stored session returned"]
    G -- yes --> I["provider.refresh(token)<br/>persist + return fresh"]
    H --> J["signOut()<br/>revoke best-effort + clear"]
    I --> J
```

| Call | Returns | Touches the store | Typed failures |
| --- | --- | --- | --- |
| `signIn(providerId, credentials)` | `AuthSession` (never null) | writes the session | `unknown_provider`, and whatever the provider throws (e.g. `invalid_credentials`) |
| `restore()` | `AuthSession?` — `null` when signed out | reads only | none of its own; a corrupted payload surfaces the raw decode error |
| `currentSession({refreshWindowMs = 60000})` | `AuthSession?` — `null` when signed out | reads, and writes only when it refreshed | `unknown_provider`, `refresh_failed` |
| `refreshNow()` | `AuthSession` (never null) | reads, then writes | `not_signed_in`, `unknown_provider`, `refresh_failed` |
| `signOut()` | `void` | deletes the session | none — revocation failures are swallowed |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L52-L110), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120)

## Step 1 — Add the Package and Import One Library

The app-facing package is `zuraffa_auth`, and its only runtime dependencies are `json_annotation`, `zorphy_annotation`, and the two family siblings `zuraffa` and `zuraffa_session` — which is precisely why it stays pure Dart. Add `zuraffa_session` explicitly only if you want the shipped `FileSessionStore` for on-disk persistence; without it the service still works, backed by an in-memory store. The whole public surface — service, port, credentials, results, token, identity, session, error, and the provider-kind enum — arrives through a **single library import**.

```yaml
dependencies:
  zuraffa_auth: ^7.6.1
  zuraffa_session: ^7.6.1   # only for FileSessionStore (real persistence)
```

```dart
import 'package:zuraffa_auth/zuraffa_auth.dart';
```

If you are working from a fresh clone of this monorepo rather than from pub.dev, the member pubspecs carry dev-only path overrides that must be stripped once before `pub get` — that procedure lives in [Fresh-Clone Setup and the Fleet Override Strip](3-fresh-clone-setup-and-the-fleet-override-strip). For choosing which adapter set matches your platform matrix, see [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix).

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L1-L16), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L18-L25), [example/pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L9-L15)

## Step 2 — Implement the Smallest Working Provider

An `AuthProvider` is the pluggable identity backend: four members, no base class to extend, no lifecycle to manage. `id` is the string your app passes to `signIn`, `kind` is one of five enum values (`password`, `oauth`, `apiKey`, `anonymous`, `biometric`) that lands in the session's identity, `signIn` turns credentials into an `AuthResult`, and `refresh` turns a rejected-soon token into a fresh one. The example below is the shipped demo provider verbatim: secret `password` signs in, anything else raises the typed `invalid_credentials`, and each refresh rotates the access token while keeping the refresh token.

```dart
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

| Member | Contract you must honour |
| --- | --- |
| `id` | Unique; the map key `AuthService` registers the provider under. A mismatch here is the `unknown_provider` error. |
| `kind` | Any `AuthProviderKind` value; copied onto `AuthIdentity.provider`. |
| `signIn(credentials)` | Return an `AuthResult` or throw `AuthException.invalidCredentials(id)`. Credentials carry `identifier`, `secret`, and a `Map<String, String> extras` for scopes or codes. |
| `refresh(token)` | Return a new `AuthToken`, or throw `AuthException.refreshFailed(id)` when the refresh token is rejected. |
| `signOut(token)` | Revoke best-effort; the service swallows anything you throw. |

Two fields deserve attention because they silently shape behaviour later. `AuthToken.expiresAt` is **epoch milliseconds** and is the *only* input to the refresh decision — leave it `null` and the token is never refreshed, regardless of the window. `AuthToken.refreshToken` is nullable; a null refresh token is the conventional signal that `refresh` cannot succeed, which is exactly the branch the demo provider takes.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L4-L63), [auth_provider_kind.dart](packages/zuraffa_auth/lib/src/domain/entities/enums/auth_provider_kind.dart#L4-L4), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L36-L85), [auth_token.zorphy.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_token/auth_token.zorphy.dart#L13-L21)

## Step 3 — Construct the Service and Decide About Restarts

`AuthService` takes four optional arguments, and the only one you will usually pass is `providers`. The `sessions` argument is the persistence seam: hand it a `SessionPort` implementation such as `FileSessionStore` and the session survives process death; omit it and the service silently defaults to a **per-instance in-memory store**, which means every cold start is signed out. That default is intentional — it makes tests and signed-out-by-default apps work with zero ceremony — but it is the single most common cause of "my session vanished on restart".

```dart
final auth = AuthService(
  providers: [DemoAuthProvider()],
  sessions: FileSessionStore(storeDir), // omit → in-memory, signed out on restart
);
```

| Constructor parameter | Default | Effect |
| --- | --- | --- |
| `providers` | `const []` | Registered by `provider.id`; an unregistered id is `unknown_provider`. |
| `sessions` | in-memory `SessionPort` | Where the session is persisted; isolated per service instance. |
| `sessionKey` | `'auth'` | The `SessionPort` id the auth session is stored under. |
| `now` | `DateTime.now().millisecondsSinceEpoch` | Clock for expiry math; injectable so tests can cross the refresh boundary deterministically. |

If your app already uses `get_it`, the package ships a composition root that registers the service as a lazy singleton over the same two contracts — the mechanics of that registration, and why it must stay lazy, are covered in [Composition Roots and the Lazy-Singleton Registration Contract](7-composition-roots-and-the-lazy-singleton-registration-contract).

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L205), [example/lib/main.dart](packages/zuraffa_auth/example/lib/main.dart#L20-L34)

## Step 4 — Sign In

A sign-in is a four-party conversation: your app asks the service, the service looks the provider up by id and delegates, the provider returns a token bundle plus a subject, and the service maps that into an `AuthSession`, persists it, and hands it back. Note the ordering guarantee that matters for security review — **a failed sign-in persists nothing**, because the write happens only after the provider has returned successfully, and an unknown provider id throws before any store access at all.

```mermaid
sequenceDiagram
    participant App
    participant Auth as AuthService
    participant P as AuthProvider
    participant Store as SessionPort
    App->>Auth: signIn('demo', credentials)
    Auth->>Auth: providers['demo'] lookup
    alt unknown id
        Auth-->>App: AuthException(unknown_provider)
    else provider found
        Auth->>P: signIn(credentials)
        P-->>Auth: AuthResult(token, subject, …)
        Auth->>Auth: build AuthSession (id, identity, timestamps)
        Auth->>Store: save(PortableSession with authJson entry)
        Auth-->>App: AuthSession
    end
```

```dart
final session = await auth.signIn(
  'demo',
  AuthCredentials(identifier: 'ada@example.dev', secret: 'password'),
);
```

The returned `AuthSession` is the object your UI renders, and its shape is worth memorising because every later call returns the same type.

| Field | Value after the call above |
| --- | --- |
| `id` | `auth-demo-ada@example.dev` — canonically `auth-<providerId>-<subject>` |
| `identity.id` / `.provider` | `'demo'` / `AuthProviderKind.password` |
| `identity.displayName` | `'ada@example.dev'`; falls back to the subject when the provider omits it |
| `identity.email` / `.subject` | `null` (no `@` handling in this provider) / the identifier |
| `token.accessToken` / `.refreshToken` / `.tokenType` | `'demo-access-1'` / `'demo-refresh-1'` / `'Bearer'` |
| `token.expiresAt` | epoch ms one hour out |
| `createdAt` / `updatedAt` | identical, stamped from the injectable clock |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L68), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L114-L133), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178), [auth_session.dart](packages/zuraffa_auth/lib/src/domain/entities/auth_session/auth_session.dart#L11-L19)

## Step 5 — Restore After a Restart

On the next cold start you call `restore()`. It is a **raw read** of the persisted session with no refresh and no provider involvement: exactly what was stored comes back, or `null` if nothing was. This is the call to make in `initState` when you want to paint the signed-in UI immediately and let token freshness be somebody else's problem — and the very next call you make, `currentSession`, is that somebody.

```dart
final restored = await auth.restore(); // AuthSession? — null when signed out
if (restored != null) {
  showHome(restored.identity.displayName);
} else {
  showSignIn();
}
```

| Situation | `restore()` result |
| --- | --- |
| A session was persisted by `signIn` | The stored `AuthSession`, token untouched even if already expired |
| Nothing ever persisted, or `signOut` ran | `null` |
| The stored payload has no `authJson` entry | `null` — reads as signed out |
| The stored payload is corrupted JSON | The underlying decode error propagates; the store is **not** silently treated as signed out |

`restore` and `currentSession` look interchangeable and are not. Choosing the wrong one is the difference between a flash of stale UI and a token that expires mid-request.

| | `restore()` | `currentSession()` |
| --- | --- | --- |
| Provider `refresh` ever called | Never | Yes, when inside the refresh window |
| Writes to the store | Never | Only when it refreshed |
| Can throw a typed auth error | No | Yes (`unknown_provider`, `refresh_failed`) |
| Use it | To decide *which screen* to show | To get a token you are about to *use* |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L99), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L157), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L99-L103), [spec.md](specs/001-auth-port/spec.md#L84-L94)

## Step 6 — Let the Session Refresh Itself

`currentSession()` is the call your authenticated screens make on every entry. It loads the session, asks one question — `now + refreshWindowMs >= expiresAt`, with the boundary **inclusive** — and either returns what it loaded or delegates to the provider, persists the fresh token over the stale one, and returns that. The default window is 60 000 ms, so a token is renewed a full minute before it dies rather than at the last possible instant.

```mermaid
flowchart TD
    A["currentSession(refreshWindowMs)"] --> B["load persisted session"]
    B --> C{"session == null ?"}
    C -- yes --> D["return null (signed out)"]
    C -- no --> E{"token.expiresAt == null ?"}
    E -- yes --> F["return session (never refreshed)"]
    E -- no --> G{"now + window >= expiresAt ?"}
    G -- no --> F
    G -- yes --> H["provider.refresh(token)"]
    H --> I["persist refreshed session"]
    I --> J["return refreshed session"]
```

```dart
// Token dies in 45s, default window is 60s → a refresh happens now.
final current = await auth.currentSession();

// Widen the safety margin for a long request; narrow it to refresh later.
final eager = await auth.currentSession(refreshWindowMs: 300000);
final lazy  = await auth.currentSession(refreshWindowMs: 5000);

// Skip the heuristic entirely and force a rotation.
final forced = await auth.refreshNow();
```

| `expiresAt` relative to `now + refreshWindowMs` | Behaviour |
| --- | --- |
| `expiresAt == null` | Returned as-is, always — the window is ignored |
| `expiresAt` far in the future | Stored session returned; provider `refresh` not called |
| `expiresAt` exactly `now + window` | Refreshed — the comparison is `>=`, the boundary belongs to refresh |
| `expiresAt` in the past | Refreshed; if the provider rejects the refresh token you get `refresh_failed`, never a stale session passed off as fresh |

There is deliberately **no silent fallback**. If the session's provider is no longer registered — you swapped the provider list between builds, or a test constructed a service without it — the refresh path raises `unknown_provider` rather than returning the expired token. And `refreshNow()` without any session raises `not_signed_in`, which makes it safe to wire straight to a button.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L88-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L135-L149), [spec.md](specs/001-auth-port/spec.md#L107-L118), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L61-L92)

## When It Fails: The Four Typed Errors

Every failure the service itself raises is an `AuthException` carrying a **stable machine-readable `code`** and a human-readable `message`. That split is what lets you branch on `code` in a UI while still showing `message` verbatim in a banner — the pattern the shipped example follows.

```dart
try {
  final session = await auth.signIn('demo', credentials);
  setState(() => _session = session);
} on AuthException catch (error) {
  setState(() => _error = '${error.code}: ${error.message}');
}
```

| `code` | Raised when | Recoverable | Typical handling |
| --- | --- | --- | --- |
| `invalid_credentials` | Your provider rejected the credentials | Yes | Re-prompt for identifier/secret; nothing was persisted |
| `unknown_provider` | No provider registered under the requested id (sign-in, refresh, or restore-then-refresh) | Yes | Fix the provider list, or register the id you are passing |
| `not_signed_in` | `refreshNow()` with no persisted session | Yes | Route to the sign-in screen |
| `refresh_failed` | The provider rejected the refresh token | Yes | Discard the session and sign in again — the stale session is never returned |

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [example/lib/main.dart](packages/zuraffa_auth/example/lib/main.dart#L135-L169), [spec.md](specs/001-auth-port/spec.md#L113-L124)

## Confirm It Works Without a Device

You do not need to run an app to prove the flow. The shipped example's widget test is **executable documentation**: it drives wrong credentials into the error banner, correct credentials into the session card, a visible access-token rotation through `refreshNow`, and a `signOut` that returns the UI to the sign-in form — all over a real `AuthService` and a persistent store double.

```sh
cd packages/zuraffa_auth/example
flutter pub get
flutter test
```

To see the same flow with your own eyes, `flutter run` the example on an android, ios, or macos target: the session card shows identity, provider, access token, and expiry, and killing and relaunching the app demonstrates `restore()` bringing the session back through `FileSessionStore`. Both the app and the test are documented in detail in [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out), and the testing philosophy behind the scripted seams in [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).

Sources: [widget_test.dart](packages/zuraffa_auth/example/test/widget_test.dart#L1-L46), [example/README.md](packages/zuraffa_auth/example/README.md#L1-L30), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L1-L34)

## Troubleshooting

| Symptom | Most likely cause | Fix |
| --- | --- | --- |
| `AuthException(unknown_provider)` on sign-in | The id you passed is not a registered `provider.id` | Match the string exactly, or add the provider to `providers: [...]` |
| `AuthException(invalid_credentials)` | Your provider's `signIn` rejected the secret | Check the branch in your `signIn`; the demo provider only accepts `password` |
| Session gone after an app restart | The default in-memory store is in use | Pass a persistent `SessionPort`, e.g. `FileSessionStore(storeDir)` |
| Token never refreshes | `AuthToken.expiresAt` is `null` | Set `expiresAt` in epoch milliseconds on every token you issue |
| Refresh happens "too early" | That is the window, not a bug — default 60 s, boundary inclusive | Tune `refreshWindowMs` per call, or narrow it |
| `AuthException(refresh_failed)` in a loop | The provider's refresh token is dead | Clear the session and re-authenticate; do not retry the refresh |
| `not_signed_in` from `refreshNow()` | Nothing persisted yet | Call `signIn` first, or use `currentSession()` which returns `null` instead |
| Sign-out appears to do nothing at the provider | Revocation is best-effort by design | The local session is cleared regardless; treat remote revocation as courtesy |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L99), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178), [spec.md](specs/001-auth-port/spec.md#L119-L124), [example/README.md](packages/zuraffa_auth/example/README.md#L7-L20)

## Where to Go Next

You now have a signed-in, self-refreshing, restart-surviving session on a pure Dart host. The natural progression from here:

- [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out) — run the shipped demo and click through every operation.
- [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures) — the contract you just implemented, field by field.
- [AuthService Lifecycle: Sign-In, Restore, Refresh Window, Best-Effort Sign-Out](10-authservice-lifecycle-sign-in-restore-refresh-window-best-effort-sign-out) — the full state machine behind the four calls.
- [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry) — what actually lands in the store, and how to swap the store.
- [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix) — replace the demo provider with a real platform adapter.
- [FirebaseAuthProvider on the Port: Anonymous, Google, and Apple Dispatch](19-firebaseauthprovider-on-the-port-anonymous-google-and-apple-dispatch) — the fastest path to a real identity backend.