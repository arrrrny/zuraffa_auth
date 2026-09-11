# Test List: 006-platform-core

> Driven to completion 2026-09-09 against
> `packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart`;
> the acceptance behaviors ride the four package suites (adapter suites
> byte-for-byte unchanged — `git diff master -- packages/*/test/` empty).

## Outer loop: acceptance behaviors

One per acceptance criterion in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| A1 | the shared machinery is proven directly: success decode, native error payloads, the common `no_credentials` → `invalid_credentials` mapping, adapter-overridable taxonomy (recoverable vs non-recoverable), verbatim unknown codes, `channel_error` wrapping, `malformed_response` guarding, and the timeout policy. | AC-1 | DONE |
| A2 | every test passes unchanged — no adapter test file is edited (the migration is behavior-invisible by construction). | AC-2 | DONE |
| A3 | its channel is a constructor plus a recoverable-code set — no envelope code of its own. | AC-3 | DONE |

## Outer loop: widget behaviors

UI acceptance scenarios (bug #830): asserted through a testWidgets pair — a view-builder subject stub plus a widget test that pumps the view and asserts the scenario.

The `kind` cell is the finder-kind taxonomy (issue #1140): the scenario verbs' predicted assertion classes — presence, absence, route-outcome, enabled-state, sequence — or `none` when no finder is derivable. `zfa tdd gen` selects the assertion template by it and refuses a row whose kind column drifted from the scenario prose; verify-red's kind gate (issue #959/#964) certifies on the same vocabulary.

| id | behavior | kind | traces | state |
| -- | -------- | ---- | ------ | ----- |

## Inner loop: unit behaviors

One per functional requirement in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| U1 | `zuraffa_auth_platform` MUST expose the shared `ChannelInvoke` | FR-001, PlatformAuthEnvelope.call | DONE |
| U2 | The typed failures MUST be built by the calling adapter: the | FR-002, PlatformAuthEnvelope.call | DONE |
| U3 | The common mapping MUST live in the core: `no_credentials` → | FR-003, PlatformAuthEnvelope.call | DONE |
| U4 | Each adapter's taxonomy MUST be a pure data table (a | FR-004, PlatformAuthEnvelope.call | DONE |
| U5 | The android/ios/macos `AuthChannel` classes MUST keep their | FR-005, AndroidAuthChannel.call, IosAuthChannel.call, MacosAuthChannel.call | DONE |
| U6 | The three adapter packages MUST depend on | FR-006, registerAndroidAuthDependencies.register, registerIosAuthDependencies.register, registerMacosAuthDependencies.register | DONE |

Seam cost: 4 of 6 unit behaviors will hand-step because return is an entity.

## Contract loop: contract behaviors

One per declared entity method, controller method and usecase in `spec.md` Layer Contracts (issue #1007). A contract test proves the implementation satisfies the DECLARED contract — a failing contract test is BLOCKED (never RED) and blocks the cycle from proceeding to GREEN.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| contract:A1 | PlatformAuthEnvelope.call(String, Map<String, Object?>) -> Future<Map<String, Object?>?> (interface method contract) | PlatformAuthEnvelope.call | DONE |

## Key entities

| entity | fields | purpose |
| ------ | ------ | ------- |
| ChannelInvoke | method: String, args: Map<String, Object?> | The injected transport seam (moved from the adapters) |
| PlatformExceptionFactory | code: String, message: String, recoverable: bool | Builds the calling adapter's own typed exception |
| AuthToken | accessToken: String, refreshToken: String?, tokenType: String, expiresAt: int?, scope: String? | Unchanged zuraffa_auth token bundle (referenced for contract continuity) |

## Layer contracts

### Function

- `PlatformAuthEnvelope`: `call(String, Map<String, Object?>) -> Future<Map<String, Object?>?>`

## Routing provenance

Per-behavior routing decisions (issue #951): what each decision consulted — a declared marker/contract row, or the labeled legacy fallback to migrate.

route: A1 -> acceptance lane [declared: type marker, spec line 29]
route: A2 -> acceptance lane [declared: type marker, spec line 31]
route: A3 -> acceptance lane [declared: type marker, spec line 33]
route: U1 -> unit lane (func surface) [declared: contract row: PlatformAuthEnvelope, spec line 76]
route: U2 -> unit lane (func surface) [declared: contract row: PlatformAuthEnvelope, spec line 76]
route: U3 -> unit lane (func surface) [declared: contract row: PlatformAuthEnvelope, spec line 76]
route: U4 -> unit lane (func surface) [declared: contract row: PlatformAuthEnvelope, spec line 76]
route: U5 -> refused [danglingReference: behavior "U5" traces to "AndroidAuthChannel.call", which names no declared contract row (Key Entities, Layer Contracts, or External Dependencies).]
route: U6 -> refused [danglingReference: behavior "U6" traces to "registerAndroidAuthDependencies.register", which names no declared contract row (Key Entities, Layer Contracts, or External Dependencies).]
route: contract:A1 -> contract lane [declared: PlatformAuthEnvelope]

