**Template Version**: `zuraffa-1.0`

# Spec: 005-macos-auth-adapter

**Feature Branch**: `005-macos-auth-adapter`

**Created**: 2026-09-09

**Status**: Draft

**Input**: GitHub issue #13 — zuraffa_auth_macos: macOS adapter package — local-authorization provider + data-protection Keychain store (platform packages 3/3).

## Summary

`packages/zuraffa_auth_macos`: a pure-Dart macOS adapter for `zuraffa_auth` —
local-authorization sign-in (LocalAuthentication-shaped) and Keychain-backed
session persistence with explicit data-protection and partition semantics,
speaking the existing `AuthProvider` / `SessionPort` contracts over one
injected channel seam. The Dart half is fully TDD-able against a scripted
fake channel; the native embedder is a documented method/error protocol.

## Acceptance Scenarios

1. **Given** a scripted macOS channel returning an authorization payload, **When** an app signs in through `MacosCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `MacosKeychainSessionStore` with the data-protection flag and partition attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end.
   **Type**: acceptance
2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw exception and never a crash.
   **Type**: acceptance
3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`.
   **Type**: acceptance

## Functional Requirements

- **FR-001**: `MacosAuthChannel` MUST wrap every platform call in the envelope
  `call(String method, Map<String, Object?> args) -> Future<Map<String,
  Object?>?>`: success payloads decode to the returned map, and a native
  error payload (carrying `code`/`message`) MUST surface as a typed
  `MacosAuthException` — never a raw generic exception.
  traces: MacosAuthChannel.call
- **FR-002**: The error taxonomy MUST map native codes to typed failures:
  `no_credentials` → `AuthException.invalidCredentials`; `user_cancelled` and
  `interaction_not_allowed` → recoverable `MacosAuthException`;
  `keychain_unavailable` and `entitlement_missing` → non-recoverable
  `MacosAuthException`; an unknown code MUST be preserved verbatim (never
  re-coded) as non-recoverable.
  traces: MacosAuthChannel.call
- **FR-003**: A channel call exceeding the configured timeout window MUST
  surface as a recoverable `MacosAuthException` with code `timeout`; the
  default window is 30 seconds and callers may inject a shorter one.
  traces: MacosAuthChannel.call
- **FR-004**: `MacosCredentialAuthProvider.signIn` MUST invoke `authorize`
  with the user's `identifier` plus the `MacosAuthContext` metadata
  (`bundleId`, `teamId`) merged into the request args, and MUST map the
  result payload into the typed `AuthResult` (token fields, `subject`,
  optional `displayName` and `email`).
  traces: MacosCredentialAuthProvider.signIn
- **FR-005**: `MacosCredentialAuthProvider.refresh` MUST invoke
  `refreshCredential` and map the payload into a fresh `AuthToken`.
  traces: MacosCredentialAuthProvider.refresh
- **FR-006**: `MacosCredentialAuthProvider.signOut` MUST be best-effort: it
  invokes `revokeCredential` but swallows every channel failure (typed or
  not) — it never throws.
  traces: MacosCredentialAuthProvider.signOut
- **FR-007**: `MacosKeychainSessionStore` MUST persist a `PortableSession` as
  its JSON envelope under the `zuraffa-auth.session.` service prefix through
  `secureWrite` and read it back through `secureRead`; a save/load round trip
  MUST preserve every field.
  traces: MacosKeychainSessionStore.save, MacosKeychainSessionStore.load
- **FR-008**: The store's keychain flavor MUST be declared and explicit:
  every store call carries the store's `dataProtection` flag (default true —
  the modern data-protection keychain, not the legacy file-based one), and
  every write additionally carries the context's `bundleId` as the partition
  owner. Every provider request carries the flag too.
  traces: MacosKeychainSessionStore.save, MacosCredentialAuthProvider.signIn
- **FR-009**: The store MUST satisfy the `SessionPort` contract: a corrupted
  stored payload reads as signed-out (`load` → null, never throws), `list`
  skips unreadable entries without losing the rest, and `delete` returns
  whether a session was removed.
  traces: MacosKeychainSessionStore.load, MacosKeychainSessionStore.list, MacosKeychainSessionStore.delete
- **FR-010**: `registerMacosAuthDependencies` MUST register the macOS
  provider (as `AuthProvider`) and the macOS store (as `SessionPort`) on the
  provided `GetIt`, and MUST honor an injected timeout by applying it to the
  wired channel.
  traces: registerMacosAuthDependencies.register

## Layer Contracts

**Function**:
- `MacosAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerMacosAuthDependencies`: `register(GetIt, {MacosAuthChannel}, {MacosAuthContext}, {Duration}, {bool}) -> void`

**Domain**:
- `MacosCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `MacosKeychainSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| MacosAuthContext | `bundleId: String`, `teamId: String` | macOS app identity metadata merged into every channel request |
| MacosAuthException | `code: String`, `message: String`, `recoverable: bool` | The typed native failure (code preserved verbatim for unknown codes) |
| AuthToken | `accessToken: String`, `refreshToken: String?`, `tokenType: String`, `expiresAt: int?`, `scope: String?` | The zuraffa_auth token bundle the provider maps channel payloads into |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `dart test` in `packages/zuraffa_auth_macos` is green end to
  end with `dart analyze` clean; the root package's suite is untouched and
  green.
- **SC-002**: `zfa tdd plan 005-macos-auth-adapter` and `--strict-routing`
  exit 0 against this spec (fully declared routing, resolvable qualified
  traces).
- **SC-003**: The scripted-channel journey (authorize → typed result →
  persist with dataProtection + partition → restore after restart) passes as
  an acceptance behavior.

## Assumptions

- The native embedder (LocalAuthentication + Keychain Services handlers
  speaking the documented method/error protocol) is out of scope — hosts
  script it in tests and implement it natively later.
- A native `timeout` error code rides FR-003's semantics (recoverable) — the
  envelope's own timeout window and a native timeout are the same failure
  class from the app's point of view.
- The channel envelope layer intentionally mirrors the android/ios adapters
  until #12 (shared `zuraffa_auth_platform` core) lands; this package is
  born on the duplicated seam and migrates with that follow-up.
- The store persists exactly one session namespace (the service prefix);
  multi-account remains out of scope as in the root package's v1.
