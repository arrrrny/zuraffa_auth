# Feature Specification: auth-port — the typed authentication service suite

**Feature Branch**: `001-auth-port`
**Created**: 2026-09-02
**Status**: Approved (brownfield: the service shipped with `1d5bc4c` carrying a
partial suite; this feature brings the remaining behavioral surface fully under
the TDD discipline)

## Summary

`zuraffa_auth` is the typed authentication half of the Zuraffa ecosystem:
pluggable `AuthProvider` adapters (password servers, OAuth IDPs, API keys,
anonymous) behind an `AuthService` that handles token auto-refresh and
persists the session through `zikzak_session` — so an authenticated app
restarts still signed in. The package shipped with 11 tests covering the
sign-in, restore, auto-refresh, and sign-out happy paths. The remaining
behavioral surface — forced refresh, refresh-failure and missing-provider
typed errors, best-effort revocation, the in-memory default store's isolation
semantics, persistence replacement and shape-mismatch handling, canonical
identity mapping, entity round-trips, and the composition root — is untested.
This feature writes the complete gap suite — per the repo's TDD workflow — so
the auth contract is pinned before any provider adapter evolves against it.

## Requirements

- **FR-001**: `AuthService.signIn` MUST authenticate against the provider
  registered under the requested id, persist the resulting session through the
  `SessionPort`, and return it; unknown provider ids MUST raise the typed
  `AuthException.unknownProvider`, and failed sign-ins MUST persist nothing.
  *(Already pinned by the shipped suite — out of this feature's additive
  scope.)*
- **FR-002**: `AuthService` MUST auto-refresh lazily: `currentSession`
  refreshes when `now + refreshWindowMs >= expiresAt` (window boundary
  inclusive) by delegating to the session's provider `refresh`, persists the
  refreshed session, and returns it; a token whose `expiresAt` is `null` MUST
  never be refreshed regardless of the window.
- **FR-003**: Refresh failures MUST be typed and recoverable:
  `refreshNow` without a persisted session raises `not_signed_in`; a provider
  rejecting the refresh token propagates `refresh_failed`; and a refresh
  against a session whose provider is no longer registered raises
  `unknown_provider` (no silent fallback to a stale token).
- **FR-004**: `AuthService.signOut` MUST be best-effort end to end: the
  provider's `signOut` (revocation) is attempted but its failures are
  swallowed, the persisted session is cleared regardless, and signing out
  with no session is a no-op; a persisted session whose provider is missing
  MUST still clear (skip the revoke, never throw).
- **FR-005**: Session persistence MUST travel through the `SessionPort` as a
  single `authJson` storage entry carrying plain JSON; re-signing in MUST
  replace the previously persisted session; a stored session whose payload
  lacks the `authJson` entry MUST read as signed out; a corrupted payload
  surfaces the underlying decode error (documented raw contract — the store
  is not silently treated as signed out); and a service constructed without
  an injected store MUST default to an in-memory `SessionPort` that is
  isolated per instance.
- **FR-006**: Identity mapping MUST be canonical: the session id is
  `auth-<providerId>-<subject>`, `displayName` falls back to the subject when
  the provider omits it, the email carries from the provider result, and the
  timestamps are stamped from the injectable clock (`createdAt == updatedAt`
  at creation; a refresh bumps `updatedAt` and keeps `createdAt`).
- **FR-007**: The generated entities (`AuthToken`, `AuthIdentity`,
  `AuthSession`) MUST round-trip `toJson` → `fromJson` preserving every
  field; `copyWith` MUST replace only the given fields; equality MUST be
  field-based (two sessions differing in any field are unequal).
- **FR-008**: The composition root `registerAuthDependencies` MUST register
  `AuthService` on the provided `GetIt` as a lazy singleton — repeated
  resolution yields the identical instance.

## Out of scope (v1)

- Real provider adapters (HTTP/OAuth transports) — providers are the plug-in
  seam; their transports live outside this package.
- `FileSessionStore` internals — zikzak_session's own contract, exercised
  here only through the `SessionPort` it implements.
- Multi-session / multi-account support — the service persists exactly one
  auth session under `sessionKey` in v1.
- Hardening the corrupted-payload contract into a typed error — the raw
  decode error surfacing is documented as-is in v1 (flagged for a future
  spec if field reports demand typed handling).
