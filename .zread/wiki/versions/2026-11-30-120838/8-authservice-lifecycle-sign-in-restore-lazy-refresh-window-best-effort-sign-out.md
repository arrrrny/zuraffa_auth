`AuthService` is the single app-facing object in `zuraffa_auth`, and its design rests on one deliberate decision: **it holds no in-memory session at all**. Every read goes to a `SessionPort`, every write goes back through it, and the object itself is a stateless translator between pluggable `AuthProvider` adapters and a persisted `AuthSession`. That decision is what makes an authenticated app restart still signed in, and it is also what dictates the service's entire failure taxonomy — because the store is the only source of truth, a missing store entry means signed out, a missing *provider* means a hard typed error, and a corrupt payload means a surfaced decode error rather than a silent logout. This page walks the four lifecycle operations (`signIn`, `restore`, `currentSession`, `signOut`) plus the forced `refreshNow`, the refresh-window arithmetic that governs lazy renewal, and the canonical identity mapping applied at session construction.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L14-L50), [spec.md](specs/001-auth-port/spec.md#L96-L106)

## The Four Collaborators and the Absence of Session State

The constructor accepts an `Iterable<AuthProvider>` which is immediately folded into a `Map<String, AuthProvider>` keyed by `provider.id`, an optional `SessionPort` that defaults to a private `_InMemorySessions` instance, a `sessionKey` defaulting to `'auth'`, and an optional `int Function()` clock defaulting to `DateTime.now().millisecondsSinceEpoch`. The injectable clock is not a test convenience bolted on afterwards — it is the mechanism by which all expiry math becomes deterministic, and the test suite drives the refresh window by pinning `now` to a constant. Because the default store is constructed inline in the initializer list, two services built without an injected store get **isolated** stores and cannot see each other's sessions, which is exactly the behavior pinned by the suite. The provider map is built once at construction and never mutated, so a session persisted by one service can outlive the provider registration of a second service — the "restart-shaped" scenario that produces `unknown_provider`.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L29-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L205), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L187-L195)

```mermaid
graph LR
    App["App code"] --> AS["AuthService<br/>(stateless)"]
    AS -->|"signIn / refresh / signOut"| P["AuthProvider<br/>by id"]
    AS -->|"load / save / delete"| S["SessionPort"]
    AS -->|"now()"| C["Clock<br/>injectable"]
    S --> E["PortableSession<br/>storage: authJson"]
    E --> J["AuthSession JSON<br/>identity + token"]
```

The diagram above shows the whole surface: `AuthService` never retains an `AuthSession` field, so the arrows to the store are traversed on *every* call. `AuthProvider` itself is a three-method port — `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, and `signOut(AuthToken) -> Future<void>` — with the last documented as best-effort and never throwing, a contract the service reinforces rather than relies upon.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L44-L63)

## Sign-In: Authenticate, Map, Persist, Return

`signIn(providerId, credentials)` performs four steps in strict order: resolve the provider from the map (throwing `AuthException.unknownProvider` when absent), delegate to `provider.signIn`, map the `AuthResult` into a fresh `AuthSession`, and persist it. Nothing is persisted before the provider succeeds, so a rejected credential leaves the store untouched — the spec states this explicitly as "failed sign-ins MUST persist nothing". The mapping step is where the canonical identity rules live: the session id is `auth-<providerId>-<subject>`, `displayName` falls back to `result.subject` when the provider omits it, `email` carries through as-is, and `createdAt` and `updatedAt` are both stamped from the same `now()` call so they are equal at creation.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L54-L68), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L114-L133), [spec.md](specs/001-auth-port/spec.md#L100-L106)

```mermaid
sequenceDiagram
    participant App
    participant Svc as AuthService
    participant Prv as AuthProvider
    participant St as SessionPort
    App->>Svc: signIn('kimi', credentials)
    Svc->>Svc: providers['kimi'] (null → unknownProvider)
    Svc->>Prv: signIn(credentials)
    Prv-->>Svc: AuthResult(token, subject, email?)
    Svc->>Svc: _newSession → id, identity, stamps
    Svc->>St: save(PortableSession{id: sessionKey})
    Svc-->>App: AuthSession
```

Persistence is idempotent by construction rather than by a delete-then-write dance: `_persist` always builds the `PortableSession` with `id: sessionKey`, so re-signing in overwrites the previous record and the store still holds exactly one session. The suite verifies this by signing in twice with different subjects and asserting `store.list()` has length one with the second subject inside the `authJson` entry.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L197-L218)

## Restore: The Raw Read With No Refresh

`restore()` is a one-liner delegating to the private `_loadRaw()`, and its contract is "the persisted session or `null`, with no refresh applied". This is the call an app makes in `initState` after a cold start, and the example app does precisely that. `_loadRaw` loads by `sessionKey`, scans the resulting `storage` list for the entry whose key equals the private constant `_kAuthJson` (`'authJson'`), returns `null` if either the session or the entry is absent, and otherwise decodes the entry's value as JSON and builds an `AuthSession` via `fromJson`.

The three-way outcome here is a documented raw contract rather than an accident. A missing `authJson` entry reads as signed out; a payload that is present but malformed **throws** the underlying `FormatException` instead of being swallowed into a signed-out state, on the reasoning that a corrupt store must not be silently treated as a logout. Both branches are pinned by tests that hand-seed the store with a wrong-key entry and with the literal string `'{"broken"'`.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L86), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L157), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L220-L232), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L125-L133)

## The Lazy Refresh Window

`currentSession({int refreshWindowMs = 60000})` is the operation apps should call from ordinary UI code, because it is the only read that renews. It loads the raw session, returns `null` when there is none, returns the session unchanged when no refresh is due, and otherwise refreshes, persists the refreshed session over the stale one, and returns it. The decision is a single predicate:

```dart
bool _needsRefresh(AuthToken token, int refreshWindowMs) {
  final expiresAt = token.expiresAt;
  if (expiresAt == null) return false;
  return now() + refreshWindowMs >= expiresAt;
}
```

Two properties of that predicate matter in practice. The comparison is `>=`, so the window boundary is **inclusive**: with a clock at `1_040_000`, a window of `10_000`, and an `expiresAt` of `1_050_000`, the sum equals the expiry and a refresh fires. And a token whose `expiresAt` is `null` is treated as non-expiring and is **never** refreshed, regardless of how large a window the caller passes — the suite asserts zero refresh calls with a window of one billion milliseconds. The default window of sixty seconds means a token is renewed one minute before it lapses, which is the practical guard against a request that starts valid and ends rejected.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L88-L99), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L135-L139), [spec.md](specs/001-auth-port/spec.md#L107-L112), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L61-L90)

```mermaid
flowchart TD
    A["currentSession(window)"] --> B["_loadRaw()"]
    B --> C{"session == null?"}
    C -->|yes| D["return null"]
    C -->|no| E{"token.expiresAt == null?"}
    E -->|yes| F["return session unchanged"]
    E -->|no| G{"now() + window >= expiresAt?"}
    G -->|no| F
    G -->|yes| H["_refresh(session)"]
    H --> I{"provider registered?"}
    I -->|no| J["throw unknown_provider"]
    I -->|yes| K["provider.refresh(token)"]
    K -->|throws| L["propagate refresh_failed"]
    K -->|ok| M["_persist(refreshed)"]
    M --> N["return refreshed"]
```

`_refresh` resolves the provider from `session.identity.id` — the *provider id*, not the subject — and throws `AuthException.unknownProvider` when that registration is gone. There is deliberately no fallback to returning the stale token, a rule the spec calls out as "no silent fallback to a stale token". On success it returns `session.copyWith(token: freshToken, updatedAt: now())`, so `createdAt` survives the refresh while `updatedAt` advances to the current clock reading.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L141-L149), [spec.md](specs/001-auth-port/spec.md#L113-L118), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L251-L268)

## refreshNow: Forced Renewal and Its Two Failure Modes

`refreshNow()` shares `_refresh` and `_persist` with the lazy path but skips the predicate entirely, making it the right call behind an explicit "refresh" button — which is exactly how the example app wires it. Its contract differs from `currentSession` in return type and in the no-session case: it returns a non-nullable `AuthSession` and throws `AuthException.notSignedIn()` when nothing is persisted, rather than returning `null`. A provider that rejects the refresh token propagates `AuthException.refreshFailed` unchanged from both entry points, so callers can branch on the stable machine-readable `code` without inspecting messages.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L101-L110), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L151-L159)

| Operation | No session persisted | Refresh due? | Persists result | Returns |
|---|---|---|---|---|
| `restore()` | `null` | never refreshes | no | `AuthSession?` |
| `currentSession({refreshWindowMs})` | `null` | refreshes when `now + window >= expiresAt` | yes, when refreshed | `AuthSession?` |
| `refreshNow()` | throws `not_signed_in` | always refreshes | yes | `AuthSession` |
| `signIn(providerId, creds)` | n/a | n/a | yes | `AuthSession` |
| `signOut()` | no-op | n/a | deletes entry | `void` |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L54-L110)

## Best-Effort Sign-Out

`signOut()` is engineered so that no failure path can leave a session persisted. It loads the raw session and returns immediately if there is none, making a sign-out with nothing signed in a pure no-op. If a session exists it looks up the provider and, only when the provider is registered, calls `provider.signOut(session.token)` with `.catchError((_) {})` attached — revocation is attempted, and any error from a downed revocation backend is swallowed. The `sessions.delete(sessionKey)` on the following line runs unconditionally, so the local clear happens whether the revoke succeeded, threw, or was skipped for a missing provider.

```mermaid
flowchart TD
    A["signOut()"] --> B["_loadRaw()"]
    B --> C{"session == null?"}
    C -->|yes| Z["return (no-op)"]
    C -->|no| D{"provider registered?"}
    D -->|no| F["sessions.delete(sessionKey)"]
    D -->|yes| E["provider.signOut(token)<br/>.catchError((_) {})"]
    E --> F
    F --> G["done — store cleared"]
```

The suite covers all three branches: a provider whose revoke throws still leaves the store empty and `restore()` returning `null`; a restart-shaped service with no providers registered performs zero revoke calls and still clears. Note that `signOut` shares `_loadRaw` with `restore`, so a corrupted `authJson` payload surfaces its `FormatException` here too rather than being masked as a successful sign-out.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L70-L80), [spec.md](specs/001-auth-port/spec.md#L119-L124), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L147-L170), [main.dart](packages/zuraffa_auth/example/lib/main.dart#L161-L169)

## Failure Taxonomy

Every error the lifecycle produces is a typed `AuthException` carrying a stable `code`, with one documented exception: JSON corruption, which surfaces the raw `FormatException` by design.

| Code | Raised by | Trigger | Recoverable |
|---|---|---|---|
| `unknown_provider` | `signIn`, `_refresh` | no provider registered under the id | yes — register the provider |
| `invalid_credentials` | provider `signIn` | provider rejected the credentials | yes — re-prompt |
| `refresh_failed` | provider `refresh` via `currentSession` / `refreshNow` | refresh token rejected or expired | yes — route to sign-in |
| `not_signed_in` | `refreshNow` | nothing persisted | yes — sign in |
| `FormatException` (raw) | `restore`, `signOut`, `currentSession` | corrupt `authJson` payload | caller-specific |

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L141-L157), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L92-L144)

## Lifecycle State View

Read together, the operations form a small state machine over a single persisted record. Sign-in creates it, restore and `currentSession` read it, refresh rewrites it in place, and sign-out removes it — with the store, not the service instance, holding the state across process restarts.

```mermaid
stateDiagram-v2
    [*] --> SignedOut
    SignedOut --> SignedIn: signIn → save(authJson)
    SignedIn --> SignedIn: currentSession (window hit) → refresh + save
    SignedIn --> SignedOut: signOut → delete (revoke best-effort)
    SignedIn --> SignedOut: re-signIn as other subject → overwrite
    SignedOut --> SignedIn: new process + restore() returns session
```

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L54-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L159-L178), [spec.md](specs/001-auth-port/spec.md#L125-L133)

## Where to Go Next

The persistence mechanics behind the `authJson` entry — the `PortableSession` envelope, storage areas, and how platform stores implement `SessionPort` — are the subject of [Session Persistence through zuraffa_session and the authJson Entry](9-session-persistence-through-zuraffa_session-and-the-authjson-entry). For the shape of the entities this service constructs and copies, including the Zorphy-generated `copyWith` and field-based equality that `_refresh` depends on, see [Generated Entities: AuthToken, AuthIdentity, AuthSession and the Zorphy Workflow](10-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow). The provider port that `AuthService` dispatches to — credentials, results, and the full typed-failure set — is documented in [The AuthProvider Port: Credentials, Results, and Typed Failures](7-the-authprovider-port-credentials-results-and-typed-failures), and the `registerAuthDependencies` lazy-singleton wiring that hands the app its single `AuthService` is covered in [Dependency Injection Composition Roots and the Lazy Singleton Contract](11-dependency-injection-composition-roots-and-the-lazy-singleton-contract). To see these calls exercised end to end in a running app, follow [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](6-the-runnable-example-app-sign-in-restore-refresh-sign-out).