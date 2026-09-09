**Template Version**: `zuraffa-1.0`

# Spec: 004-ios-auth-adapter

**Feature Branch**: `004-ios-auth-adapter`

**Created**: 2026-09-09

**Status**: Draft

**Input**: GitHub issue #10 — zuraffa_auth_ios: iOS adapter package — Apple-authorization provider + Keychain session store (platform packages 2/3).

## Summary

`packages/zuraffa_auth_ios`: a pure-Dart iOS adapter for `zuraffa_auth` —
platform-authorization sign-in (Sign in with Apple-shaped) and Keychain-backed
session persistence with a declared accessibility policy, both speaking the
existing `AuthProvider` / `SessionPort` contracts over one injected channel
seam. The Dart half is fully TDD-able against a scripted fake channel; the
native embedder is a documented method/error protocol.

## Acceptance Scenarios

1. **Given** a scripted iOS channel returning an authorization payload, **When** an app signs in through `IosCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `IosKeychainSessionStore` with the declared accessibility policy attached, and a fresh store instance restores it — the authorize → persist → restore journey end to end.
   **Type**: acceptance
2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw exception and never a crash.
   **Type**: acceptance
3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`.
   **Type**: acceptance

## Functional Requirements

- **FR-001**: `IosAuthChannel` MUST wrap every platform call in the envelope
  `call(String method, Map<String, Object?> args) -> Future<Map<String,
  Object?>?>`: success payloads decode to the returned map, and a native
  error payload (carrying `code`/`message`) MUST surface as a typed
  `IosAuthException` — never a raw generic exception.
  traces: IosAuthChannel.call
- **FR-002**: The error taxonomy MUST map native codes to typed failures:
  `no_credentials` → `AuthException.invalidCredentials`; `user_cancelled` and
  `biometry_lockout` → recoverable `IosAuthException`; `keychain_unavailable`
  → non-recoverable `IosAuthException`; an unknown code MUST be preserved
  verbatim (never re-coded) as non-recoverable.
  traces: IosAuthChannel.call
- **FR-003**: A channel call exceeding the configured timeout window MUST
  surface as a recoverable `IosAuthException` with code `timeout`; the
  default window is 30 seconds and callers may inject a shorter one.
  traces: IosAuthChannel.call
- **FR-004**: `IosCredentialAuthProvider.signIn` MUST invoke `authorize` with
  the user's `identifier` plus the `IosAuthContext` metadata (`bundleId`,
  `teamId`) merged into the request args, and MUST map the result payload
  into the typed `AuthResult` (token fields, `subject`, optional
  `displayName` and `email`).
  traces: IosCredentialAuthProvider.signIn
- **FR-005**: `IosCredentialAuthProvider.refresh` MUST invoke
  `refreshCredential` and map the payload into a fresh `AuthToken`.
  traces: IosCredentialAuthProvider.refresh
- **FR-006**: `IosCredentialAuthProvider.signOut` MUST be best-effort: it
  invokes `revokeCredential` but swallows every channel failure (typed or
  not) — it never throws.
  traces: IosCredentialAuthProvider.signOut
- **FR-007**: `IosKeychainSessionStore` MUST persist a `PortableSession` as
  its JSON envelope under the `zuraffa-auth.session.` service prefix through
  `secureWrite` and read it back through `secureRead`; a save/load round trip
  MUST preserve every field; and every write MUST carry the store's declared
  accessibility policy in the request args.
  traces: IosKeychainSessionStore.save, IosKeychainSessionStore.load
- **FR-008**: The accessibility policy MUST be declared and validated: the
  known values are `whenUnlocked`, `afterFirstUnlock`, and `always`; an
  unknown policy value MUST surface as a non-recoverable `IosAuthException`
  with code `invalid_policy` at the first write, never silently coerced.
  traces: IosKeychainSessionStore.save
- **FR-009**: The store MUST satisfy the `SessionPort` contract: a corrupted
  stored payload reads as signed-out (`load` → null, never throws), `list`
  skips unreadable entries without losing the rest, and `delete` returns
  whether a session was removed.
  traces: IosKeychainSessionStore.load, IosKeychainSessionStore.list, IosKeychainSessionStore.delete
- **FR-010**: `registerIosAuthDependencies` MUST register the iOS provider
  (as `AuthProvider`) and the iOS store (as `SessionPort`) on the provided
  `GetIt`, and MUST honor an injected timeout by applying it to the wired
  channel.
  traces: registerIosAuthDependencies.register

## Layer Contracts

**Function**:
- `IosAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerIosAuthDependencies`: `register(GetIt, {IosAuthChannel}, {IosAuthContext}, {Duration}, {IosKeychainPolicy}) -> void`

**Domain**:
- `IosCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `IosKeychainSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| IosAuthContext | `bundleId: String`, `teamId: String` | iOS app identity metadata merged into every channel request |
| IosAuthException | `code: String`, `message: String`, `recoverable: bool` | The typed native failure (code preserved verbatim for unknown codes) |
| IosKeychainPolicy | `value: String` | The declared accessibility policy attached to every Keychain write |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `dart test` in `packages/zuraffa_auth_ios` is green end to end
  with `dart analyze` clean; the root package's suite is untouched and green.
- **SC-002**: `zfa tdd plan 004-ios-auth-adapter` and `--strict-routing`
  exit 0 against this spec (fully declared routing, resolvable qualified
  traces).
- **SC-003**: The scripted-channel journey (authorize → typed result →
  persist with the declared policy → restore after restart) passes as an
  acceptance behavior.

## Assumptions

- The native embedder (Sign in with Apple + Keychain services handlers
  speaking the documented method/error protocol) is out of scope — hosts
  script it in tests and implement it natively later.
- `always` is declared for completeness; hosts on modern iOS are expected to
  declare `afterFirstUnlock` (the composition root's default).
- The store persists exactly one session namespace (the service prefix);
  multi-account remains out of scope as in the root package's v1.
- A native `timeout` error code rides FR-003's semantics (recoverable) —
  the envelope's own timeout window and a native timeout are the same
  failure class from the app's point of view.
