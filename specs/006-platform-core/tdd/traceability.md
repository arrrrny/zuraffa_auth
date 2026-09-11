# Traceability: 006-platform-core

Coverage proof for `zfa tdd plan` (bug #846): every FR/AC requirement statement maps to a behavior row or an explicit manual declaration. Verify re-checks the hash — a spec edited after plan is drift (exit 3, re-plan required).

<!-- tdd:traceability
spec-hash: sha256:771a8805c2f641c82f5c5dee96ec591f98f03c26646791b63655f07355b458be
statements: 9
automated: 9
manual: 0
open-gaps: 0
-->

| requirement | line | statement | behavior | status |
| --- | --- | --- | --- | --- |
| AC-1 | 28 | 1. **Given** the new `zuraffa_auth_platform` package, **When** its suite runs, **Then** the shared machinery is proven directly: success decode, native error payloads, the common `no_credentials` → `invalid_credentials` mapping, adapter-overridable taxonomy (recoverable vs non-recoverable), verbatim unknown codes, `channel_error` wrapping, `malformed_response` guarding, and the timeout policy. | A1 | automated |
| AC-2 | 30 | 2. **Given** the refactored android/ios/macos adapters delegating to the core, **When** all four package suites run, **Then** every test passes unchanged — no adapter test file is edited (the migration is behavior-invisible by construction). | A2 | automated |
| AC-3 | 32 | 3. **Given** a fourth platform adapter (web, windows…), **When** it adopts the core, **Then** its channel is a constructor plus a recoverable-code set — no envelope code of its own. | A3 | automated |
| FR-001 | 37 | - **FR-001**: `zuraffa_auth_platform` MUST expose the shared `ChannelInvoke` | U1 | automated |
| FR-002 | 45 | - **FR-002**: The typed failures MUST be built by the calling adapter: the | U2 | automated |
| FR-003 | 49 | - **FR-003**: The common mapping MUST live in the core: `no_credentials` → | U3 | automated |
| FR-004 | 54 | - **FR-004**: Each adapter's taxonomy MUST be a pure data table (a | U4 | automated |
| FR-005 | 62 | - **FR-005**: The android/ios/macos `AuthChannel` classes MUST keep their | U5 | automated |
| FR-006 | 67 | - **FR-006**: The three adapter packages MUST depend on | U6 | automated |

