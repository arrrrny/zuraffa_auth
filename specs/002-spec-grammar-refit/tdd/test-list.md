# Test List: 002-spec-grammar-refit

> Driven to completion 2026-09-09. U9 was added mid-loop when the A1/A2 gate
> runs exposed the method-qualification rule (see cycle-log Cycle 7).

## Outer loop: acceptance behaviors

One per acceptance criterion in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| A1 | the gate exits 0 and writes the derived test list (today: exit 3, contract drift naming the missing Template Version marker). | AC-1 | DONE |
| A2 | the gate exits 0 — every acceptance scenario routes by its declared `Type` marker and every FR `traces:` name resolves to a declared contract row. | AC-2 | DONE |
| A3 | every topic is still normatively asserted (MUST-language) under its FR, with no new normative behavior added and none dropped. | AC-3 | DONE |
| A4 | the spec-grammar conformance suite passes — and fails naming the missing element when any grammar element (Template Version pin, Type markers, resolvable traces, declared contract rows, entity table, SC/Assumptions sections) is absent. | AC-4 | DONE |

## Outer loop: widget behaviors

UI acceptance scenarios (bug #830): asserted through a testWidgets pair — a view-builder subject stub plus a widget test that pumps the view and asserts the scenario.

The `kind` cell is the finder-kind taxonomy (issue #1140): the scenario verbs' predicted assertion classes — presence, absence, route-outcome, enabled-state, sequence — or `none` when no finder is derivable. `zfa tdd gen` selects the assertion template by it and refuses a row whose kind column drifted from the scenario prose; verify-red's kind gate (issue #959/#964) certifies on the same vocabulary.

| id | behavior | kind | traces | state |
| -- | -------- | ---- | ------ | ----- |

## Inner loop: unit behaviors

One per functional requirement in `spec.md`.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| U1 | The refined `specs/001-auth-port/spec.md` MUST pin `Template Version` to `zuraffa-1.0` in its metadata header. | FR-001 | DONE |
| U2 | The refined spec MUST present its scenarios as prioritized, independently testable user stories whose acceptance scenarios each carry a declared `Type` routing marker on the line after the Given/When/Then header. | FR-002 | DONE |
| U3 | Every FR of the refined spec that exercises a service seam MUST carry a `traces:` continuation line naming declared contract rows, and no trace name may dangle (every name must be declared by a Layer Contracts row or a Key Entities row). | FR-003, SpecConformance.check | DONE |
| U4 | The refined spec MUST declare the auth service surface under `## Layer Contracts` as `name(Params) -> Return` rows covering `AuthService`, `AuthProvider`, `SessionPort`, and the composition root. | FR-004, SpecConformance.check | DONE |
| U5 | The refined spec MUST declare the three generated entities (`AuthToken`, `AuthIdentity`, `AuthSession`) in a 3-column `### Key Entities` table (`Entity \| Fields \| Purpose`). | FR-005, SpecConformance.check | DONE |
| U6 | The refined spec MUST carry `## Success Criteria` (measurable outcomes) and `## Assumptions` sections, with the v1 out-of-scope boundaries of the original spec preserved under Assumptions. | FR-006 | DONE |
| U7 | The refit MUST be grammar-only: the normative semantics of the original FR-001..FR-008 (provider-mediated sign-in with typed errors; lazy inclusive-window auto-refresh with the null-expiry escape; typed refresh failures including unknown-provider; best-effort sign-out that always clears; single-entry `authJson` persistence with replace/missing/corrupted semantics; canonical identity mapping with clock-stamped timestamps; entity round-trip/copyWith/equality contracts; lazy-singleton composition root) MUST each remain normatively asserted, with no normative behavior added, dropped, or weakened. | FR-007, SpecConformance.check | DONE |
| U8 | The repo's Dart suite MUST include a spec-grammar conformance guard (`test/spec_grammar_conformance_test.dart`) driving a `SpecConformance` subject that checks FR-001..FR-007 against the refined spec on disk and reports one named violation per defect. | FR-008, SpecConformance.check | DONE |
| U9 | a trace may qualify a declared contract row's method (`Row.method`, the strict gate's disambiguation rule); the row part must be declared, the violation names the full token | FR-003, SpecConformance.check | DONE | test/spec_grammar_conformance_test.dart |

## Contract loop: contract behaviors

One per declared entity method, controller method and usecase in `spec.md` Layer Contracts (issue #1007). A contract test proves the implementation satisfies the DECLARED contract — a failing contract test is BLOCKED (never RED) and blocks the cycle from proceeding to GREEN.

| id | behavior | traces | state |
| -- | -------- | ------ | ----- |
| contract:A1 | SpecConformance.check(SpecSource) -> ConformanceReport (interface method contract) | SpecConformance.check | DONE |
| contract:A2 | ConformanceReport.violations() -> List (usecase contract) | ConformanceReport.violations | DONE |

## Key entities

| entity | fields | purpose |
| ------ | ------ | ------- |
| SpecSource | path: String, markdown: String | The spec file under audit, loaded from disk |
| ConformanceReport | ok: bool, violations: List<String> | One named violation per grammar defect; empty list means conformant |
| AuthToken | access: String, refresh: String, expiresAt: DateTime? | (declared by the refined 001 spec; re-declared here as a trace target example) |

## Layer contracts

### Function

- `SpecConformance`: `check(SpecSource) -> ConformanceReport`
### Domain

- `ConformanceReport`: `violations() -> List`

## Routing provenance

Per-behavior routing decisions (issue #951): what each decision consulted — a declared marker/contract row, or the labeled legacy fallback to migrate.

route: A1 -> acceptance lane [declared: type marker, spec line 26]
route: A2 -> acceptance lane [declared: type marker, spec line 28]
route: A3 -> acceptance lane [declared: type marker, spec line 43]
route: A4 -> acceptance lane [declared: type marker, spec line 58]
route: U1 -> unit lane [fallback: legacy description classifier matched — trace FR to a declared contract row]
route: U2 -> unit lane [fallback: legacy description classifier matched — trace FR to a declared contract row]
route: U3 -> unit lane (func surface) [declared: contract row: SpecConformance, spec line 89]
route: U4 -> unit lane (func surface) [declared: contract row: SpecConformance, spec line 89]
route: U5 -> unit lane (func surface) [declared: contract row: SpecConformance, spec line 89]
route: U6 -> unit lane [fallback: legacy description classifier matched — trace FR to a declared contract row]
route: U7 -> unit lane (func surface) [declared: contract row: SpecConformance, spec line 89]
route: U8 -> unit lane (func surface) [declared: contract row: SpecConformance, spec line 89]
route: contract:A1 -> contract lane [declared: SpecConformance]
route: contract:A2 -> contract lane [declared: ConformanceReport]

