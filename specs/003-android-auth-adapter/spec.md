**Template Version**: `zuraffa-1.0`

# Spec: 003-android-auth-adapter

**Feature Branch**: `003-android-auth-adapter`

**Created**: 2026-09-09

**Status**: Draft

**Input**: GitHub issue #8 — zuraffa_auth_android: Android adapter package — Credential-Manager provider + encrypted session store (platform packages 1/3).

## Summary

`zuraffa_auth` speaks typed contracts — `AuthProvider` for pluggable identity
providers, `SessionPort` for persistence — but has no Android adapter. This
feature ships `packages/zuraffa_auth_android`: a pure-Dart Android adapter
whose credential sign-in (Credential-Manager-shaped), token refresh/revocation,
and encrypted session persistence (EncryptedSharedPreferences-shaped) speak
exactly those contracts over one injected platform-channel seam. The Dart half
is fully TDD-able against a scripted fake channel; the native embedder is a
documented method/error protocol, not part of this feature.

## Acceptance Scenarios

1. **Given** a scripted Android channel returning a credential payload, **When** an app signs in through `AndroidCredentialAuthProvider`, **Then** it receives the mapped typed `AuthResult`, the session persists through `AndroidSecureSessionStore`, and a fresh store instance restores it — the sign-in → persist → restore journey end to end.
   **Type**: acceptance
2. **Given** the channel reporting `user_cancelled` (and `no_credentials`), **When** sign-in is attempted, **Then** the failure surfaces as a typed error carrying the native code and the correct recoverability — never a raw `PlatformException`-style string and never a crash.
   **Type**: acceptance
3. **Given** a persisted session, **When** the app restarts (a new service built on the same store), **Then** the user is still signed in through `restore`.
   **Type**: acceptance

## Functional Requirements

- **FR-001**: `AndroidAuthChannel` MUST wrap every platform call in the
  envelope `call(String method, Map<String, Object?> args) -> Future<Map<String,
  Object?>?>`: success payloads decode to the returned map, and a native error
  payload (carrying `code`/`message`) MUST surface as a typed
  `AndroidAuthException` — never a raw generic exception.
  traces: AndroidAuthChannel.call
- **FR-002**: The error taxonomy MUST map native codes to typed failures:
  `no_credentials` → `AuthException.invalidCredentials`; `user_cancelled` and
  `api_unavailable` → recoverable `AndroidAuthException`; `crypto_failed` →
  non-recoverable `AndroidAuthException`; an unknown code MUST be preserved
  verbatim (never re-coded) as non-recoverable.
  traces: AndroidAuthChannel.call
- **FR-003**: A channel call exceeding the configured timeout window MUST
  surface as a recoverable `AndroidAuthException` with code `timeout`; the
  default window is 30 seconds and callers may inject a shorter one.
  traces: AndroidAuthChannel.call
- **FR-004**: `AndroidCredentialAuthProvider.signIn` MUST invoke
  `getCredential` with the user's `identifier` plus the `AndroidAuthContext`
  metadata (`packageName`, `signatureHash`) merged into the request args, and
  MUST map the result payload into the typed `AuthResult` (token fields,
  `subject`, optional `displayName` and `email`).
  traces: AndroidCredentialAuthProvider.signIn
- **FR-005**: `AndroidCredentialAuthProvider.refresh` MUST invoke
  `refreshCredential` and map the payload into a fresh `AuthToken`.
  traces: AndroidCredentialAuthProvider.refresh
- **FR-006**: `AndroidCredentialAuthProvider.signOut` MUST be best-effort:
  it invokes `revokeCredential` but swallows every channel failure (typed or
  not) — it never throws.
  traces: AndroidCredentialAuthProvider.signOut
- **FR-007**: `AndroidSecureSessionStore` MUST persist a `PortableSession` as
  its JSON envelope under the `auth-session:` key prefix through `secureWrite`
  and read it back through `secureRead`; a save/load round trip MUST preserve
  every field (id, name, origin, timestamps, cookies, storage).
  traces: AndroidSecureSessionStore.save, AndroidSecureSessionStore.load
- **FR-008**: The store MUST satisfy the `SessionPort` contract: a corrupted
  stored payload reads as signed-out (`load` → null, never throws), `list`
  skips unreadable entries without losing the rest, and `delete` returns
  whether a session was removed.
  traces: AndroidSecureSessionStore.load, AndroidSecureSessionStore.list, AndroidSecureSessionStore.delete
- **FR-009**: `registerAndroidAuthDependencies` MUST register the Android
  provider (as `AuthProvider`) and the Android store (as `SessionPort`) on the
  provided `GetIt` so the root composition root can consume them unchanged.
  traces: registerAndroidAuthDependencies.register

## Layer Contracts

**Function**:
- `AndroidAuthChannel`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`
- `registerAndroidAuthDependencies`: `register(GetIt, {AndroidAuthChannel}, {AndroidAuthContext}, {Duration}) -> void`

**Domain**:
- `AndroidCredentialAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`
- `AndroidSecureSessionStore`: `save(PortableSession) -> Future<void>`, `load(String) -> Future<PortableSession?>`, `list() -> Future<List<PortableSession>>`, `delete(String) -> Future<bool>`

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| AndroidAuthContext | `packageName: String`, `signatureHash: String` | Android app identity metadata merged into every channel request |
| AndroidAuthException | `code: String`, `message: String`, `recoverable: bool` | The typed native failure (code preserved verbatim for unknown codes) |
| AuthToken | `accessToken: String`, `refreshToken: String?`, `tokenType: String`, `expiresAt: int?`, `scope: String?` | The zuraffa_auth token bundle the provider maps channel payloads into |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `dart test` in `packages/zuraffa_auth_android` is green end to
  end with `dart analyze` clean; the root package's suite is untouched and
  green.
- **SC-002**: `zfa tdd plan 003-android-auth-adapter` and `--strict-routing`
  exit 0 against this spec (fully declared routing, resolvable qualified
  traces).
- **SC-003**: The scripted-channel journey (sign-in → typed result → persist
  → restore after restart) passes as an acceptance behavior.

## Assumptions

- The native embedder (Kotlin Credential Manager + EncryptedSharedPreferences
  handlers speaking the documented method/error protocol) is out of scope —
  the channel is the seam; hosts script it in tests and implement it natively
  later.
- The store persists exactly one session namespace (the `auth-session:`
  prefix); multi-account remains out of scope as in the root package's v1.
- Method-channel transport wiring (Flutter/pigeon or FFI) is deliberately not
  included — this package is transport-agnostic by design (the channel is
  injected), matching the ecosystem's pure-Dart package style.
