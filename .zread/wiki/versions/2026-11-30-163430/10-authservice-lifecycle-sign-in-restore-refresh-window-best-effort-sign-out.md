`AuthService` is the single app-facing object that turns a set of pluggable `AuthProvider` adapters into a coherent session lifecycle: it authenticates, mints a canonical `AuthSession`, persists it, restores it after an app restart, lazily refreshes expiring tokens inside a configurable window, and signs out on a best-effort basis. This page walks that lifecycle end to end — the four public operations, the exact refresh-window predicate, the typed-failure contract, and the deliberate asymmetry between refresh (which throws) and sign-out (which never does). The constructor is deliberately tiny: providers keyed by id, an optional `SessionPort`, an optional storage key, and an injectable clock so every time-dependent branch is deterministically testable.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L28-L50), [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L1-L24)

## The Lifecycle at a Glance

Before examining each operation, it helps to see how they relate. Every public method funnels through two private helpers — `_loadRaw` (read the persisted session) and `_persist` (write it back) — so the store is the single source of truth and the in-memory service holds no session state of its own. That design is what makes restart survival trivial: a brand-new `AuthService` over the same store resumes exactly where the old one left off.

```mermaid
flowchart TD
    A[signIn providerId, credentials] -->|provider.signIn| B[_newSession]
    B --> C[_persist]
    C --> D[AuthSession returned]

    E[restore] --> F[_loadRaw]
    F --> G[AuthSession? or null]

    H[currentSession refreshWindowMs] --> F
    H -->|needs refresh| I[_refresh via provider.refresh]
    I --> C
    H -->|fresh enough| J[session unchanged]

    K[refreshNow] --> F
    K -->|no session| L[throw not_signed_in]
    K --> I

    M[signOut] --> F
    M -->|provider found| N[provider.signOut best-effort]
    N --> O[sessions.delete]
    M -->|no session / no provider| O
```

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L52-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L178)

## Sign-In: Authenticate, Map, Persist

`signIn` is the only entry point that creates state. It looks the provider up by the caller-supplied `providerId`, throws `AuthException.unknownProvider` when the id is not registered, delegates the actual credential check to `provider.signIn`, maps the returned `AuthResult` into a canonical `AuthSession` via `_newSession`, persists it, and returns it. A failed sign-in never reaches `_persist`, so nothing is written — a guarantee the shipped suite pins explicitly by asserting the store stays empty after a rejected credential.

The mapping in `_newSession` is where several small but load-bearing conventions live: the session id is `auth-<providerId>-<subject>`, the identity's `displayName` falls back to the subject when the provider omits one, and `createdAt` and `updatedAt` are both stamped from the injectable clock so they are equal at creation.

| Field | Source | Fallback / Rule |
| --- | --- | --- |
| `session.id` | computed | `auth-<providerId>-<subject>` |
| `identity.id` | `providerId` | the registration key |
| `identity.provider` | `provider.kind` | the `AuthProviderKind` enum |
| `identity.displayName` | `result.displayName` | falls back to `result.subject` |
| `identity.email` | `result.email` | nullable passthrough |
| `identity.subject` | `result.subject` | provider-assigned id |
| `token` | `result.token` | the issued `AuthToken` bundle |
| `createdAt` / `updatedAt` | `now()` | equal at creation |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L56-L68), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L114-L133), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L30-L73), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L235-L249)

## Restore: Restart Survival Without Refresh

`restore` is the narrowest method in the class — a single call to `_loadRaw` with no refresh, no clock consultation, and no provider lookup. It returns the persisted session verbatim, or `null` when nothing is stored. This is the operation an app calls on launch to answer "was I signed in?" before deciding whether to hit the network. Because it never touches a provider, `restore` succeeds even in a service constructed with an empty provider list, which is exactly the restart-shaped scenario the tests exercise by building a second `AuthService` over the same store.

There is one deliberately raw edge in `_loadRaw`: a stored payload that lacks the `authJson` entry reads as `null` (signed out), but a payload that is present yet corrupted surfaces the underlying `FormatException` rather than being silently swallowed. The spec documents this as an intentional contract — the store is not silently treated as signed-out when its bytes are unreadable.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L84-L86), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L151-L157), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L76-L103), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L220-L232)

## The Refresh Window: Lazy, Boundary-Inclusive, Null-Safe

The heart of the lifecycle is the refresh decision, and it lives entirely in one predicate, `_needsRefresh`. A token needs refreshing when `now() + refreshWindowMs >= expiresAt` — note the `>=`, which makes the window boundary inclusive: a token that expires exactly at the edge of the window is refreshed, not served stale. A token whose `expiresAt` is `null` is never refreshed, regardless of how large the window is, because there is no expiry to reason about.

`currentSession` is the lazy driver: it loads the raw session, returns it untouched when `_needsRefresh` is false, and otherwise calls `_refresh`, persists the result, and returns the fresh session. `refreshNow` is the eager sibling — it skips the predicate entirely, always refreshes, and throws `not_signed_in` when there is no session to refresh. Both route through the same `_refresh` helper, which resolves the session's provider by `identity.id`, calls `provider.refresh`, and returns `session.copyWith(token: freshToken, updatedAt: now())` — bumping `updatedAt` while preserving `createdAt`.

| Condition | `currentSession` behavior | `refreshNow` behavior |
| --- | --- | --- |
| No persisted session | returns `null` | throws `not_signed_in` |
| `expiresAt == null` | returns session, no refresh | always refreshes |
| `now + window < expiresAt` | returns session, no refresh | always refreshes |
| `now + window >= expiresAt` | refreshes, persists, returns | refreshes, persists, returns |
| Provider not registered | throws `unknown_provider` | throws `unknown_provider` |
| Provider rejects refresh token | propagates `refresh_failed` | propagates `refresh_failed` |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L88-L110), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L135-L149), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L61-L121), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L251-L268)

## Refresh Failures Are Typed, Never Silent

A recurring theme across the lifecycle is that failure modes are typed and recoverable rather than swallowed. The refresh path is the strictest about this: there is no silent fallback to a stale token. When the session's provider has been removed between restarts, `_refresh` raises `unknown_provider`; when the provider itself rejects the refresh token, the `refresh_failed` it throws propagates unchanged through both `currentSession` and `refreshNow`. The suite pins all three refresh-time failures — `not_signed_in`, `refresh_failed`, and `unknown_provider` — as distinct `AuthException` codes.

This strictness is the intentional counterweight to sign-out's leniency. The service's philosophy is: reads and refreshes must be honest about what went wrong so the app can react, while teardown must always succeed so the user is never trapped in a signed-in state.

Sources: [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L88-L120), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L141-L149), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L92-L144)

## Best-Effort Sign-Out: Clear First, Revoke If You Can

`signOut` inverts every other method's priorities. It loads the raw session and returns immediately (a no-op) when none exists. When a session is present, it attempts the provider's revocation only if that provider is still registered, wraps the call in `.catchError((_) {})` so any revocation failure is swallowed, and then unconditionally deletes the persisted session. The ordering matters: the delete happens regardless of whether the revoke ran, threw, or was skipped because the provider was gone.

The result is a teardown that cannot fail. Two suite cases make the guarantee concrete: one where the provider's `signOut` throws (the session is still cleared), and one where the persisted session's provider was never re-registered after a restart (the revoke is skipped, the session is still cleared, and nothing throws).

| Scenario | Revoke attempted? | Persisted session cleared? | Throws? |
| --- | --- | --- | --- |
| No session | no | n/a (already empty) | never |
| Provider present, revoke succeeds | yes | yes | never |
| Provider present, revoke throws | yes (swallowed) | yes | never |
| Provider missing after restart | no (skipped) | yes | never |

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L70-L80), [auth_provider.dart](packages/zuraffa_auth/lib/src/domain/permission/auth_provider.dart#L61-L62), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L147-L170), [auth_test.dart](packages/zuraffa_auth/test/auth_test.dart#L158-L176)

## The Injectable Clock and the Default Store

Two constructor defaults shape how the lifecycle behaves in practice. The clock, `now`, defaults to `DateTime.now().millisecondsSinceEpoch` but is injectable, which is why every refresh-window test can pin time to a fixed integer and assert exact boundary behavior. The session store defaults to a private `_InMemorySessions` when none is injected — and because that default is constructed fresh per `AuthService` instance, two default-constructed services get isolated stores and cannot see each other's sessions. Apps that need restart survival inject a real `SessionPort` (a `FileSessionStore`, for instance); apps that don't get a self-contained, signed-out-by-default service.

Sources: [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L40-L50), [auth_service.dart](packages/zuraffa_auth/lib/src/auth_service.dart#L185-L205), [auth_service_suite_test.dart](packages/zuraffa_auth/test/auth_service_suite_test.dart#L172-L195)

## Where to Go Next

The lifecycle above is only half the story — the other half is where the session bytes actually live. Continue to [Session Persistence via zuraffa_session and the authJson Storage Entry](11-session-persistence-via-zuraffa_session-and-the-authjson-storage-entry) for the storage-entry mechanics behind `_loadRaw` and `_persist`. For the shape of the objects flowing through this lifecycle, see [Generated Entities (AuthToken, AuthIdentity, AuthSession) and the Zorphy Workflow](12-generated-entities-authtoken-authidentity-authsession-and-the-zorphy-workflow). To understand the provider contract that `signIn`, `refresh`, and `signOut` delegate to, read [The AuthProvider Port: Credentials, Results, and Typed Failures](9-the-authprovider-port-credentials-results-and-typed-failures). And for a runnable demonstration of the full cycle, see [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out).