# Traceability: 002-spec-grammar-refit

Coverage proof for `zfa tdd plan` (bug #846): every FR/AC requirement statement maps to a behavior row or an explicit manual declaration. Verify re-checks the hash — a spec edited after plan is drift (exit 3, re-plan required).

<!-- tdd:traceability
spec-hash: sha256:7ffb6707a8fcbd3f96ba0a98cec90c411f5f24f858bcc6de583fb9f1e724a1dc
statements: 12
automated: 12
manual: 0
open-gaps: 0
-->

| requirement | line | statement | behavior | status |
| --- | --- | --- | --- | --- |
| AC-1 | 25 | 1. **Given** the refined `specs/001-auth-port/spec.md` pinned to `zuraffa-1.0`, **When** `zfa tdd plan 001-auth-port` runs from a project root containing it, **Then** the gate exits 0 and writes the derived test list (today: exit 3, contract drift naming the missing Template Version marker). | A1 | automated |
| AC-2 | 27 | 2. **Given** the refined spec, **When** `zfa tdd plan 001-auth-port --strict-routing` runs, **Then** the gate exits 0 — every acceptance scenario routes by its declared `**Type**` marker and every FR `traces:` name resolves to a declared contract row. | A2 | automated |
| AC-3 | 42 | 1. **Given** the frozen list of normative topics from the original 8 FRs, **When** the refined spec is scanned, **Then** every topic is still normatively asserted (MUST-language) under its FR, with no new normative behavior added and none dropped. | A3 | automated |
| AC-4 | 57 | 1. **Given** the repo suite, **When** `dart test` runs against the refined spec, **Then** the spec-grammar conformance suite passes — and fails naming the missing element when any grammar element (Template Version pin, Type markers, resolvable traces, declared contract rows, entity table, SC/Assumptions sections) is absent. | A4 | automated |
| FR-001 | 72 | - **FR-001**: The refined `specs/001-auth-port/spec.md` MUST pin `**Template Version**` to `zuraffa-1.0` in its metadata header. | U1 | automated |
| FR-002 | 73 | - **FR-002**: The refined spec MUST present its scenarios as prioritized, independently testable user stories whose acceptance scenarios each carry a declared `**Type**` routing marker on the line after the Given/When/Then header. | U2 | automated |
| FR-003 | 74 | - **FR-003**: Every FR of the refined spec that exercises a service seam MUST carry a `traces:` continuation line naming declared contract rows, and no trace name may dangle (every name must be declared by a Layer Contracts row or a Key Entities row). | U3 | automated |
| FR-004 | 76 | - **FR-004**: The refined spec MUST declare the auth service surface under `## Layer Contracts` as `name(Params) -> Return` rows covering `AuthService`, `AuthProvider`, `SessionPort`, and the composition root. | U4 | automated |
| FR-005 | 78 | - **FR-005**: The refined spec MUST declare the three generated entities (`AuthToken`, `AuthIdentity`, `AuthSession`) in a 3-column `### Key Entities` table (`Entity \| Fields \| Purpose`). | U5 | automated |
| FR-006 | 80 | - **FR-006**: The refined spec MUST carry `## Success Criteria` (measurable outcomes) and `## Assumptions` sections, with the v1 out-of-scope boundaries of the original spec preserved under Assumptions. | U6 | automated |
| FR-007 | 81 | - **FR-007**: The refit MUST be grammar-only: the normative semantics of the original FR-001..FR-008 (provider-mediated sign-in with typed errors; lazy inclusive-window auto-refresh with the null-expiry escape; typed refresh failures including unknown-provider; best-effort sign-out that always clears; single-entry `authJson` persistence with replace/missing/corrupted semantics; canonical identity mapping with clock-stamped timestamps; entity round-trip/copyWith/equality contracts; lazy-singleton composition root) MUST each remain normatively asserted, with no normative behavior added, dropped, or weakened. | U7 | automated |
| FR-008 | 83 | - **FR-008**: The repo's Dart suite MUST include a spec-grammar conformance guard (`test/spec_grammar_conformance_test.dart`) driving a `SpecConformance` subject that checks FR-001..FR-007 against the refined spec on disk and reports one named violation per defect. | U8 | automated |

