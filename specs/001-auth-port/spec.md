# Feature Specification: auth-port — the typed authentication service suite

**Template Version**: `zuraffa-1.0`

**Feature Branch**: `001-auth-port`
**Created**: 2026-09-02
**Status**: Approved (brownfield: the service shipped with `1d5bc4c` carrying a
partial suite; this feature brings the remaining behavioral surface fully under
the TDD discipline. Refined 2026-09-09 to the zuraffa-1.0 template grammar —
a grammar-only refit delivered by `002-spec-grammar-refit`; the FR semantics
below are the original, unchanged.)

**Input**: The typed authentication service suite of the `zuraffa_auth`
package (repository goal; tracked for the refit as issue #6).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sign in and stay signed in across restarts (Priority: P1)

A developer application signs its user in through one of the registered
providers; the service authenticates against that provider only, persists the
session as a single portable JSON entry, and restores it on the next run —
so a restarted app is still signed in. Failed sign-ins persist nothing.

**Why this priority**: Without sign-in and persistence nothing else in the
service has value; this is the core journey.

**Independent Test**: Can be fully tested by registering a scripted provider,
signing in, and re-restoring through a fresh service over the same store.

**Acceptance Scenarios**:

1. **Given** a provider registered under the requested id, **When** the user signs in with valid credentials, **Then** the service returns the provider-authenticated session and persists it through the `SessionPort`.
   **Type**: acceptance
2. **Given** an unknown provider id, **When** the user signs in, **Then** the service raises the typed `AuthException.unknownProvider` and nothing is persisted.
   **Type**: acceptance
3. **Given** a persisted session, **When** a new service instance restores against the same store, **Then** the user is still signed in.
   **Type**: acceptance

---

### User Story 2 - Sessions refresh themselves and fail typed (Priority: P1)

A long-lived application keeps its session fresh without user interaction:
reads refresh lazily inside the configured window, and every refresh failure
is a typed, recoverable error — never a silent fallback to a stale token.

**Why this priority**: Auto-refresh is the difference between a session
library and a security liability; the typed failures are what make it
recoverable in UI flows.

**Independent Test**: Can be fully tested by scripting an injectable clock and
a refresh-capable provider across the boundary, failure, and missing-provider
paths.

**Acceptance Scenarios**:

1. **Given** a session whose expiry falls inside the refresh window, **When** the app reads the current session, **Then** the service delegates the refresh to the session's provider, persists, and returns the fresh token.
   **Type**: acceptance
2. **Given** the provider rejects a refresh token, **When** a refresh is attempted, **Then** the typed `refresh_failed` error propagates and the stale session is never silently returned as fresh.
   **Type**: acceptance

---

### User Story 3 - Sign out is best-effort and always clears (Priority: P2)

A user signing out expects the local session to be gone no matter what: the
provider revocation is attempted but its failures are swallowed, and a
missing provider never blocks the clear.

**Why this priority**: The clear must be unconditional for security; the
revocation is courtesy.

**Independent Test**: Can be fully tested by scripting a throwing and a
missing provider over a seeded store and asserting the cleared state.

**Acceptance Scenarios**:

1. **Given** a persisted session whose provider revocation throws, **When** the user signs out, **Then** the persisted session is still cleared and no error surfaces.
   **Type**: acceptance

---

### Edge Cases

- What happens when a refresh fires against a session whose provider is no
  longer registered? The typed `unknown_provider` error propagates — no
  silent fallback to a stale token.
- What happens when a stored payload lacks the `authJson` entry or is
  corrupted? Missing entry reads as signed out; a corrupted payload surfaces
  the underlying decode error (documented raw contract).
- What happens when two services share no store? A service constructed
  without an injected store defaults to an in-memory `SessionPort` isolated
  per instance.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `AuthService.signIn` MUST authenticate against the provider
  registered under the requested id, persist the resulting session through the
  `SessionPort`, and return it; unknown provider ids MUST raise the typed
  `AuthException.unknownProvider`, and failed sign-ins MUST persist nothing.
  *(Already pinned by the shipped suite — it was the one FR explicitly out of
  the additive gap-coverage scope.)*
  traces: AuthService.signIn, SessionPort.save, AuthProvider.signIn
- **FR-002**: `AuthService` MUST auto-refresh lazily: `currentSession`
  refreshes when `now + refreshWindowMs >= expiresAt` (window boundary
  inclusive) by delegating to the session's provider `refresh`, persists the
  refreshed session, and returns it; a token whose `expiresAt` is `null` MUST
  never be refreshed regardless of the window.
  traces: AuthService.currentSession, AuthProvider.refresh, AuthToken
- **FR-003**: Refresh failures MUST be typed and recoverable:
  `AuthService.refreshNow` without a persisted session raises `not_signed_in`;
  a provider rejecting the refresh token propagates `refresh_failed`; and a
  refresh against a session whose provider is no longer registered raises
  `unknown_provider` (no silent fallback to a stale token).
  traces: AuthService.refreshNow, AuthProvider.refresh
- **FR-004**: `AuthService.signOut` MUST be best-effort end to end: the
  provider's `signOut` (revocation) is attempted but its failures are
  swallowed, the persisted session is cleared regardless, and signing out
  with no session is a no-op; a persisted session whose provider is missing
  MUST still clear (skip the revoke, never throw).
  traces: AuthService.signOut, SessionPort.delete, AuthProvider.signOut
- **FR-005**: Session persistence MUST travel through the `SessionPort` as a
  single `authJson` storage entry carrying plain JSON; re-signing in MUST
  replace the previously persisted session; a stored session whose payload
  lacks the `authJson` entry MUST read as signed out; a corrupted payload
  surfaces the underlying decode error (documented raw contract — the store
  is not silently treated as signed out); and a service constructed without
  an injected store MUST default to an in-memory `SessionPort` that is
  isolated per instance.
  traces: SessionPort.save, SessionPort.load, AuthSession
- **FR-006**: Identity mapping MUST be canonical: the `AuthIdentity` session
  id is `auth-<providerId>-<subject>`, `displayName` falls back to the subject
  when the provider omits it, the email carries from the provider result, and
  the timestamps are stamped from the injectable clock (`createdAt == updatedAt`
  at creation; a refresh bumps `updatedAt` and keeps `createdAt`).
  traces: AuthIdentity
- **FR-007**: The generated entities (`AuthToken`, `AuthIdentity`,
  `AuthSession`) MUST round-trip `toJson` → `fromJson` preserving every
  field; `copyWith` MUST replace only the given fields; equality MUST be
  field-based (two sessions differing in any field are unequal).
  traces: AuthToken, AuthIdentity, AuthSession
- **FR-008**: The composition root `registerAuthDependencies` MUST register
  `AuthService` on the provided `GetIt` as a lazy singleton — repeated
  resolution yields the identical instance.
  traces: registerAuthDependencies

## Layer Contracts

**Function**:
- `AuthService`: `signIn(String, AuthCredentials) -> Future<AuthSession>`, `restore() -> Future<AuthSession?>`, `currentSession({int}) -> Future<AuthSession?>`, `refreshNow() -> Future<AuthSession>`, `signOut() -> Future<void>`
- `registerAuthDependencies`: `register(GetIt, {Iterable<AuthProvider>}, {SessionPort}) -> void`

**Domain**:
- `AuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `SessionPort`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| AuthToken | `accessToken: String`, `refreshToken: String?`, `tokenType: String`, `expiresAt: int?`, `scope: String?` | The issued token bundle a provider hands out and refreshes |
| AuthIdentity | `id: String`, `provider: AuthProviderKind`, `displayName: String`, `email: String?`, `subject: String` | The canonical, provider-derived user identity |
| AuthSession | `id: String`, `token: AuthToken`, `identity: AuthIdentity`, `createdAt: int`, `updatedAt: int` | The persisted unit (token + identity) restored across restarts |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Every FR-002..FR-008 behavior is covered by a proven,
  test-first suite (18/18 behaviors PROVEN; deliberate-mutant sweep 18/18
  killed — see `tdd/verification.md`).
- **SC-002**: `dart test` is green end to end with `dart analyze` clean.
- **SC-003**: A restarted application holding a persisted session reads as
  signed in through `restore` without new credentials.

## Assumptions

- Real provider adapters (HTTP/OAuth transports) are out of scope — providers
  are the plug-in seam; their transports live outside this package.
- `FileSessionStore` internals are zuraffa_session's own contract, exercised
  here only through the `SessionPort` it implements.
- Multi-session / multi-account support is out of scope — the service
  persists exactly one auth session under `sessionKey` in v1.
- Hardening the corrupted-payload contract into a typed error is out of scope
  — the raw decode error surfacing is documented as-is in v1 (flagged for a
  future spec if field reports demand typed handling).
