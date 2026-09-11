**Template Version**: `zuraffa-1.0`

# Spec: 006-platform-core

**Feature Branch**: `006-platform-core`

**Created**: 2026-09-09

**Status**: Draft

**Input**: GitHub issue #12 — Extract a shared zuraffa_auth_platform core (channel envelope) — android/ios/macos adapters duplicate it.

## Summary

The three platform adapters duplicate the channel envelope almost verbatim —
`packages/zuraffa_auth_ios/lib/src/ios_auth_channel.dart` and
`packages/zuraffa_auth_android/lib/src/android_auth_channel.dart` differ by
exactly 10 lines (the taxonomy case labels), and
`packages/zuraffa_auth_macos` was born on the same shape. This feature ships
`packages/zuraffa_auth_platform`: the shared envelope machinery (decode,
typed-error plumbing, timeout policy, `channel_error`/`malformed_response`
wrapping, the common `no_credentials` mapping) with each adapter's taxonomy
reduced to a pure data table. The android/ios/macos channels become thin
delegates; their public suites prove the migration changed no behavior.

## Acceptance Scenarios

1. **Given** the new `zuraffa_auth_platform` package, **When** its suite runs, **Then** the shared machinery is proven directly: success decode, native error payloads, the common `no_credentials` → `invalid_credentials` mapping, adapter-overridable taxonomy (recoverable vs non-recoverable), verbatim unknown codes, `channel_error` wrapping, `malformed_response` guarding, and the timeout policy.
   **Type**: acceptance
2. **Given** the refactored android/ios/macos adapters delegating to the core, **When** all four package suites run, **Then** every test passes unchanged — no adapter test file is edited (the migration is behavior-invisible by construction).
   **Type**: acceptance
3. **Given** a fourth platform adapter (web, windows…), **When** it adopts the core, **Then** its channel is a constructor plus a recoverable-code set — no envelope code of its own.
   **Type**: acceptance

## Functional Requirements

- **FR-001**: `zuraffa_auth_platform` MUST expose the shared `ChannelInvoke`
  typedef and the envelope machinery `PlatformAuthEnvelope.call` wrapping one platform
  call: success payloads decode to the returned map, a native error payload
  (carrying `code`/`message`) surfaces as a typed failure, a thrown non-typed
  transport failure wraps as `channel_error` (non-recoverable), a non-map
  payload surfaces as `malformed_response` (non-recoverable), and a call past
  the timeout window surfaces as `timeout` (recoverable).
  traces: PlatformAuthEnvelope.call
- **FR-002**: The typed failures MUST be built by the calling adapter: the
  machinery takes an exception factory and always constructs the adapter's
  own exception type, so the adapters' public types never change.
  traces: PlatformAuthEnvelope.call
- **FR-003**: The common mapping MUST live in the core: `no_credentials` →
  `AuthException.invalidCredentials` (code `invalid_credentials`, native
  message preserved). Native `timeout` codes ride the recoverable semantics
  through the adapter's recoverable set.
  traces: PlatformAuthEnvelope.call
- **FR-004**: Each adapter's taxonomy MUST be a pure data table (a
  recoverable-code set): codes in the set map to the adapter's typed
  exception with `recoverable: true`, everything else to `recoverable:
  false` with the code preserved verbatim. The adapter tables are:
  android `user_cancelled`/`api_unavailable`; ios
  `user_cancelled`/`biometry_lockout`; macos
  `user_cancelled`/`interaction_not_allowed`; all three include `timeout`.
  traces: PlatformAuthEnvelope.call
- **FR-005**: The android/ios/macos `AuthChannel` classes MUST keep their
  public surface (names, constructors, `invoke`/`timeout` fields, `call`
  signatures) and delegate to the core machinery — their files shrink to the
  constructor, the recoverable set, and the delegation.
  traces: AndroidAuthChannel.call, IosAuthChannel.call, MacosAuthChannel.call
- **FR-006**: The three adapter packages MUST depend on
  `zuraffa_auth_platform` in the federated-monorepo convention (hosted
  `^1.0.0`, with the sibling path override for local development); no
  adapter test file may be edited in this feature.
  traces: registerAndroidAuthDependencies.register, registerIosAuthDependencies.register, registerMacosAuthDependencies.register

## Layer Contracts

**Function**:
- `PlatformAuthEnvelope`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`

**Domain**:

(none — the core owns no data entities; adapter exception types stay in the
adapters)

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| ChannelInvoke | `method: String`, `args: Map<String, Object?>` | The injected transport seam (moved from the adapters) |
| PlatformExceptionFactory | `code: String`, `message: String`, `recoverable: bool` | Builds the calling adapter's own typed exception |
| AuthToken | `accessToken: String`, `refreshToken: String?`, `tokenType: String`, `expiresAt: int?`, `scope: String?` | Unchanged zuraffa_auth token bundle (referenced for contract continuity) |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `zuraffa_auth_platform`'s suite is green with `dart analyze`
  clean, covering every machinery path directly.
- **SC-002**: The android/ios/macos suites pass **byte-for-byte unchanged**
  (their test files untouched by the diff) with `dart analyze` clean
  everywhere; the root suite stays green.
- **SC-003**: `zfa tdd plan 006-platform-core` and `--strict-routing` exit 0
  against this spec.
- **SC-004**: The three adapter channel files each shrink to delegation +
  data (no decode/timeout/wrap logic remains in any adapter).

## Assumptions

- The adapter exception types (`AndroidAuthException`, `IosAuthException`,
  `MacosAuthException`) stay where they are — unifying them into one core
  type would change public API, which this feature forbids.
- The core depends on `zuraffa_auth` for `AuthException`, following the
  repo's federated-monorepo template (hosted constraints; sibling path
  override stripped on publish) — the layout the repo adopted in the
  publishable-monorepo restructure.
- A native `timeout` error code remains recoverable via the adapters'
  recoverable sets (declared in specs 004/005); the core itself only owns
  the envelope's own timeout window.
