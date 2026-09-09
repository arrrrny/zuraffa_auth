# Feature Specification: spec-grammar-refit — refine the current specs to the zuraffa-1.0 grammar

**Template Version**: `zuraffa-1.0`

**Feature Branch**: `002-spec-grammar-refit`

**Created**: 2026-09-09

**Status**: Draft

**Input**: GitHub issue #6 — Refine specs/001-auth-port to the latest zuraffa spec grammar (zuraffa-1.0).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The 001 spec passes the current toolchain gates (Priority: P1)

A maintainer runs the repo's specs through the zuraffa TDD toolchain. The toolchain gates on the `zuraffa-1.0` template grammar; the current `specs/001-auth-port/spec.md` predates it and is refused with contract drift before any plan can be derived, so the spec cannot drive a new test list without a manual rewrite every time.

**Why this priority**: Without grammar conformance the spec is dead weight — no toolchain step can consume it. Every downstream benefit (strict routing, trace integrity, machine-derived test lists) is blocked behind this.

**Independent Test**: Can be fully tested by running `zfa tdd plan 001-auth-port` from a project root containing the refined spec and observing exit 0 with a derived test list.

**Acceptance Scenarios**:

1. **Given** the refined `specs/001-auth-port/spec.md` pinned to `zuraffa-1.0`, **When** `zfa tdd plan 001-auth-port` runs from a project root containing it, **Then** the gate exits 0 and writes the derived test list (today: exit 3, contract drift naming the missing Template Version marker).
   **Type**: acceptance
2. **Given** the refined spec, **When** `zfa tdd plan 001-auth-port --strict-routing` runs, **Then** the gate exits 0 — every acceptance scenario routes by its declared `**Type**` marker and every FR `traces:` name resolves to a declared contract row.
   **Type**: acceptance

---

### User Story 2 - The refit is grammar-only, never a semantic rewrite (Priority: P2)

A maintainer diffing the refit must be able to confirm the 8 functional requirements of 001 still mean exactly what they meant: the refresh window and its boundary, the typed refresh failures, best-effort sign-out, the SessionPort persistence contract, canonical identity mapping, entity round-trips, and the composition root. A "refinement" that silently redefines behavior would invalidate the merged, audited TDD evidence (PR #4).

**Why this priority**: The refit's entire value is preserving proven semantics in the new grammar; if semantics drift, the audit trail is broken and the refit is worse than useless.

**Independent Test**: Can be fully tested by a conformance check that every normative statement of the old FR-001..FR-008 survives into the refined spec (matched by frozen topic keys), plus a human-readable diff review.

**Acceptance Scenarios**:

1. **Given** the frozen list of normative topics from the original 8 FRs, **When** the refined spec is scanned, **Then** every topic is still normatively asserted (MUST-language) under its FR, with no new normative behavior added and none dropped.
   **Type**: acceptance

---

### User Story 3 - A durable conformance guard stops future drift (Priority: P3)

A future edit to `specs/001-auth-port/spec.md` (or a copy-paste authoring mistake in a future spec) drops a marker or dangles a trace. Without a guard the drift surfaces only when someone next runs the toolchain gates — possibly after the spec has already misled a reader. The repo's Dart suite should catch it at every `dart test` run.

**Why this priority**: Protection, not enablement — the refit works without it, but the guard is what keeps the grammar honest over time.

**Independent Test**: Can be fully tested by deliberately corrupting one grammar element in a scratch copy of the spec and observing the conformance suite fail naming that element.

**Acceptance Scenarios**:

1. **Given** the repo suite, **When** `dart test` runs against the refined spec, **Then** the spec-grammar conformance suite passes — and fails naming the missing element when any grammar element (Template Version pin, Type markers, resolvable traces, declared contract rows, entity table, SC/Assumptions sections) is absent.
   **Type**: acceptance

---

### Edge Cases

- What happens when an FR's `traces:` names a row that no Layer Contract or Key Entity row declares? The strict gate refuses naming the spec line (dangling reference), and the conformance suite reports the dangling name.
- What happens when a scenario carries a `**Type**` marker inside a fenced code block (documentation, not declaration)? The parser ignores fenced content; the conformance suite counts only unfenced markers.
- What happens when the template grammar itself bumps (e.g. `zuraffa-1.1`)? Out of scope here — the pin stays `zuraffa-1.0`, the version the current toolchain (zfa 6.2.2) implements; a future refit spec bumps the pin.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The refined `specs/001-auth-port/spec.md` MUST pin `**Template Version**` to `zuraffa-1.0` in its metadata header.
- **FR-002**: The refined spec MUST present its scenarios as prioritized, independently testable user stories whose acceptance scenarios each carry a declared `**Type**` routing marker on the line after the Given/When/Then header.
- **FR-003**: Every FR of the refined spec that exercises a service seam MUST carry a `traces:` continuation line naming declared contract rows, and no trace name may dangle (every name must be declared by a Layer Contracts row or a Key Entities row).
            traces: SpecConformance
- **FR-004**: The refined spec MUST declare the auth service surface under `## Layer Contracts` as `name(Params) -> Return` rows covering `AuthService`, `AuthProvider`, `SessionPort`, and the composition root.
            traces: SpecConformance
- **FR-005**: The refined spec MUST declare the three generated entities (`AuthToken`, `AuthIdentity`, `AuthSession`) in a 3-column `### Key Entities` table (`Entity | Fields | Purpose`).
            traces: SpecConformance
- **FR-006**: The refined spec MUST carry `## Success Criteria` (measurable outcomes) and `## Assumptions` sections, with the v1 out-of-scope boundaries of the original spec preserved under Assumptions.
- **FR-007**: The refit MUST be grammar-only: the normative semantics of the original FR-001..FR-008 (provider-mediated sign-in with typed errors; lazy inclusive-window auto-refresh with the null-expiry escape; typed refresh failures including unknown-provider; best-effort sign-out that always clears; single-entry `authJson` persistence with replace/missing/corrupted semantics; canonical identity mapping with clock-stamped timestamps; entity round-trip/copyWith/equality contracts; lazy-singleton composition root) MUST each remain normatively asserted, with no normative behavior added, dropped, or weakened.
            traces: SpecConformance
- **FR-008**: The repo's Dart suite MUST include a spec-grammar conformance guard (`test/spec_grammar_conformance_test.dart`) driving a `SpecConformance` subject that checks FR-001..FR-007 against the refined spec on disk and reports one named violation per defect.
            traces: SpecConformance

## Layer Contracts

**Function**:
- `SpecConformance`: `check(SpecSource) -> ConformanceReport`

**Domain**:
- `ConformanceReport`: `violations() -> List`

**Presentation**:

(none — this feature has no UI surface)

### Key Entities

| Entity | Fields | Purpose |
| -- | -- | -- |
| SpecSource | `path: String`, `markdown: String` | The spec file under audit, loaded from disk |
| ConformanceReport | `ok: bool`, `violations: List<String>` | One named violation per grammar defect; empty list means conformant |
| AuthToken | `access: String`, `refresh: String`, `expiresAt: DateTime?` | (carried from the refined 001 spec's entity vocabulary; no FR of this feature traces to it — the row keeps the shared entity names visible for the trace-resolution contract) |

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `zfa tdd plan 001-auth-port` exits 0 from a project root containing the refined spec and writes a derived test list (baseline: exit 3, contract drift).
- **SC-002**: `zfa tdd plan 001-auth-port --strict-routing` exits 0 against the refined spec.
- **SC-003**: `dart test` is green with the new conformance suite included, and the existing 30-test auth suite is untouched and green.
- **SC-004**: Corrupting any single grammar element in a scratch copy of the refined spec makes exactly the conformance suite fail, naming that element.

## Assumptions

- `specs/001-auth-port` is the only spec in this repo today; the conformance guard targets it by path and generalizes by convention (future specs are authored from the zuraffa-1.0 template directly and get their own checks as they land).
- The toolchain grammar in force is zfa 6.2.2's (`zuraffa-1.0` is the sole known template version); gate evidence is captured by running the real `zfa tdd plan` gates from a sandbox project root (`--project`) so the committed historical `tdd/` artifacts of 001 remain untouched.
- The original spec's `Out of scope (v1)` prose moves into `## Assumptions` (its four bullets preserved verbatim in meaning); `## Out of scope` is not a zuraffa-1.0 template section.
- The auth behavior suite, its TDD artifacts (`specs/001-auth-port/tdd/`), and all library code are frozen by this feature — it reads the spec, it does not touch `lib/`.
