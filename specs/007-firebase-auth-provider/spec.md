**Template Version**: `zuraffa-1.0`

# Spec: 007-firebase-auth-provider

**Feature Branch**: `007-firebase-auth-provider`

**Created**: 2026-10-30

**Status**: Draft

**Input**: GitHub issue #21 — Firebase AuthProvider on the AuthProvider port — anonymous/Google/Apple + vendure token stream (zik_zak spec 1206, FR-7/US4).

## Summary

The family ships adapters for Credential-Manager (Android), Apple-authorization
(iOS), and local-authorization (macOS) — but no Firebase provider, and zik_zak's
auth is Firebase-centric. This feature adds the family's fourth adapter: a
Firebase `AuthProvider` speaking the existing port contract for anonymous,
Google, and Apple sign-in, with a deliberate port extension — a
credential-stream capability the vendure-style token exchange consumes
(short-lived identity token in, storefront session out) — plus session restore
and auto-refresh through the existing zuraffa_session persistence. The
pure-Dart-testable logic (method dispatch, token lifecycle, failure taxonomy)
lives in the app-facing package behind an in-memory gateway test double; the
platform plumbing (firebase_auth, google_sign_in, sign_in_with_apple) becomes an
implementation detail of the federated `zuraffa_auth_firebase` package, so the
consuming app ends with zero direct imports of any of them.

## Acceptance Scenarios

1. **Given** a scripted in-memory Firebase gateway returning a credential
   payload, **When** an app signs in through `FirebaseAuthProvider` with each
   of the three methods (anonymous, Google, Apple), **Then** each dispatches
   its gateway method, receives the mapped typed `AuthResult`, and the session
   persists through the `AuthService`/`SessionPort` stack.
   **Type**: acceptance
2. **Given** the gateway reporting a credential change — sign-in, token
   refresh, and signed-out — **When** the consumer subscribes to
   `credentialStream`, **Then** it receives the current credential on
   subscription and every subsequent change, with signed-out delivered as a
   `null` element, and no Firebase type ever crosses the port boundary.
   **Type**: acceptance
3. **Given** a persisted session, **When** the app restarts (a new service
   built on the same store), **Then** the user is still signed in through
   `restore` with no sign-in re-prompt, and a session expiring inside the
   refresh window auto-refreshes through the gateway's token lifecycle.
   **Type**: acceptance
4. **Given** the gateway reporting a cancelled sign-in, a network failure, and
   a provider-specific error, **When** sign-in is attempted, **Then** each
   failure surfaces typed and correctly recoverable — never a raw plugin
   exception.
   **Type**: acceptance

## Functional Requirements

- **FR-001**: `FirebaseAuthProvider` MUST implement the `AuthProvider` port
  for the three sign-in methods — anonymous, Google, Apple — dispatching on
  its configured `FirebaseSignInMethod` to the gateway methods
  `signInAnonymously` / `signInWithGoogle` / `signInWithApple`, merging
  `AuthCredentials.extras` into the request args, and mapping the result
  payload into the typed `AuthResult` (`uid` → `subject`, `idToken` → the
  identity token's `accessToken`, `expiresAt`/`displayName`/`email` carried
  through). No Firebase type may leak past the boundary.
  traces: FirebaseAuthProvider.signIn
- **FR-002**: `FirebaseAuthProvider` MUST report `AuthProviderKind.anonymous`
  for the anonymous method and `AuthProviderKind.oauth` for Google and Apple,
  with a default id `firebase-<method>` (overridable) so the three method
  instances can coexist in one `AuthService`.
  traces: FirebaseAuthProvider.kind, FirebaseAuthProvider.id
- **FR-003**: The port MUST be extended deliberately with
  `CredentialStreamProvider`: a provider that can drive a long-lived
  token-exchange flow exposes `credentialStream` — a broadcast stream of
  `AuthResult?` where the current credential arrives on subscription, every
  subsequent change arrives as it happens, and a `null` element is
  signed-out. For exchange flows the identity token is the result token's
  `accessToken` (short-lived JWT the backend verifies) and `subject` is the
  provider user id.
  traces: CredentialStreamProvider.credentialStream
- **FR-004**: `FirebaseAuthProvider` MUST implement `CredentialStreamProvider`
  over the gateway's `credentialChanges` event stream, mapping a
  `{uid, idToken, …}` payload to the credential snapshot and treating a
  payload with a null `uid` or null `idToken` (and a null payload) as
  signed-out — the same shape the vendure-style exchange consumes.
  traces: FirebaseAuthProvider.credentialStream
- **FR-005**: `FirebaseAuthProvider.refresh` MUST invoke the gateway's
  `refreshToken` with the current token's fields plus a forced refresh flag
  and map the payload into a fresh `AuthToken`; a signed-out refresh surfaces
  as the typed `AuthException.invalidCredentials` per the shared envelope
  rule.
  traces: FirebaseAuthProvider.refresh
- **FR-006**: `FirebaseAuthProvider.signOut` MUST be best-effort: it invokes
  the gateway's `signOut` but swallows every failure (typed or not) — it
  never throws.
  traces: FirebaseAuthProvider.signOut
- **FR-007**: The injected Firebase seam (`FirebaseAuthGateway`) MUST be an
  abstract interface — `call(String method, Map<String, Object?> args) ->
  Future<Map<String, Object?>?>` for request/response and
  `events(String method, Map<String, Object?> args) -> Stream<Object?>` for
  the credential-change stream — fully implementable in memory, so every
  behavior above is testable without a live Firebase project.
  traces: FirebaseAuthGateway.call, FirebaseAuthGateway.events
- **FR-008**: The federated package `zuraffa_auth_firebase` MUST own the
  platform plumbing: the envelope-and-taxonomy channel over the seam
  (`FirebaseAuthChannel`), the plugin-wired gateway bridging
  firebase_auth/google_sign_in/sign_in_with_apple, and the composition root
  registering the three method instances on `GetIt`. The channel taxonomy
  MUST classify `user_cancelled`, `network_request_failed`,
  `too_many_requests` and `timeout` as recoverable, map `no_credentials` to
  `AuthException.invalidCredentials`, and preserve unknown codes verbatim as
  non-recoverable — never a raw plugin exception.
  traces: FirebaseAuthChannel.call, FirebaseAuthChannel.events, registerFirebaseAuthDependencies.register
- **FR-009**: Session restore and auto-refresh MUST work through the existing
  `AuthService`/zuraffa_session stack unchanged: a sign-in through the
  provider persists via `SessionPort`, a fresh service over the same store
  restores the same identity without a sign-in re-prompt, and
  `currentSession` refreshes a token expiring inside the window through the
  provider's `refresh`.
  traces: AuthService.restore, AuthService.currentSession

## Layer Contracts

**Function**:
- `FirebaseAuthGateway`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`, `events(String, Map<String, Object?>) -> Stream<Object?>`
- `registerFirebaseAuthDependencies`: `register(GetIt, {FirebaseAuthGateway}) -> void`

**Domain**:
- `FirebaseAuthProvider`: `signIn(AuthCredentials) -> Future<AuthResult>`, `refresh(AuthToken) -> Future<AuthToken>`, `signOut(AuthToken) -> Future<void>`, `credentialStream -> Stream<AuthResult?>`
- `CredentialStreamProvider`: `credentialStream -> Stream<AuthResult?>`

### Key Entities

- **FirebaseSignInMethod** (`enum`): `anonymous`, `google`, `apple` — the
  dispatch axis of one provider instance.
- **FirebaseAuthException** (`FirebaseAuthException`): typed adapter failure —
  `code`, `message`, `recoverable`.
- **AuthResult** (existing port entity, reused): the credential snapshot —
  token `accessToken` is the short-lived identity token a storefront exchange
  consumes; `subject` is the provider user id.

## Risks & Mitigations

- Plugin API drift (google_sign_in 7.x, sign_in_with_apple 8.x) — the
  plugin-wired gateway is the only file importing the plugins, so drift is
  contained there; the protocol is documented in the package README.
- A consumer wiring the gateway before `Firebase.initializeApp` — documented
  as a setup precondition; the envelope surfaces the raw failure typed
  (`channel_error`).
