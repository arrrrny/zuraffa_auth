# Cycle Log: 002-spec-grammar-refit

Append only. The feature's subject is a spec file: the guard
(`test/spec_grammar_conformance_test.dart`, driving
`lib/src/spec_conformance/spec_conformance.dart`) is written test-first and
the "implementation" is the zuraffa-1.0 refit of `specs/001-auth-port/spec.md`.
Green-first behaviors (no natural red was possible) follow the repo's
brownfield deliberate-mutant protocol: inject, observe failing via the
profile's single command, revert byte-for-byte (verified by diff against the
pre-injection copy).

## Baseline

- suite: `dart test` -> 47 passed (30 auth + init bootstrap + 1 pre-existing? no:
  30 = 11 shipped + bootstrap + 18 gap suite; baseline before this feature =
  30). Analyzer clean.
- toolchain drift observed (the feature's reason to exist):
  `zfa tdd plan 001-auth-port` -> `contract drift — missing
  **Template Version** marker … No test list was written.`
- profile: `.specify/memory/tdd-profile.md` (present; setup skipped).

## Cycle 1 (phase 0, natural red): guard written first — U1..U6 observed red

- test: `test/spec_grammar_conformance_test.dart` (new, 17 tests at this point)
- red: `dart test test/spec_grammar_conformance_test.dart` -> 6 failed / 11
  passed. U1..U6 each failed naming its element against the legacy spec:
  pin missing; no user stories; no acceptance scenarios; 4 required contract
  rows undeclared; Key Entities missing; Success Criteria + Assumptions
  missing. U7 (semantic freeze), U8 (one violation per defect) and the two
  contract behaviors passed on first run — no natural red exists for them
  (the legacy spec already asserts every frozen topic; the defect-counting
  property is not spec-dependent). Their reds follow as deliberate mutants.
- note: three guard defects were caught BY the fixture contract tests during
  this cycle and fixed before the red was accepted as honest: empty param
  lists (`signOut()`) wrongly flagged as malformed signatures; `traces:`
  missed without `multiLine`; `###` sub-headings closing the `##` section
  scan (level() counted indentation instead of heading depth).

## Cycle 2 (green): the refit — U1..U6 green

- change: `specs/001-auth-port/spec.md` rewritten in the zuraffa-1.0 grammar
  (pin; 3 prioritized user stories with Type-marked scenarios; FR-001..008
  preserved with traces; Layer Contracts rows with truthful signatures
  matching the shipped API; 3-column Key Entities; SC-001..003; the v1
  out-of-scope bullets moved to Assumptions).
- green: 17/17 guard tests; full suite 47 passed; analyzer clean.

## Cycle 3 (mutant, U7): frozen-topic drop

- mutant: every `best-effort` occurrence removed from the refined spec.
  (First injection removed one occurrence and survived — the story title
  still asserted the topic; re-injected against all occurrences.)
- observed: `dart test … --plain-name "U7:"` -> failed:
  `frozen normative topic "best-effort" is no longer asserted`.
- reverted: spec restored byte-identical (diff against pre-injection copy).

## Cycle 4 (mutant, U8): duplicate violation entry

- mutant: `_checkTemplatePin` adds a second (`'pin scanned twice'`) entry.
- observed: two-defect fixture yields 3 violations (expected 2) -> U8 failed.
- reverted.

## Cycle 5 (mutant, contract:A1): check ignores its input

- mutant: `check` returns `ConformanceReport(violations)` immediately
  (short-circuit — no element ever audited).
- observed: `--plain-name "removing the pin"` -> failed (expected violation
  absent). Reverted.

## Cycle 6 (mutant, contract:A2): violations() returns a mutable list

- mutant: `List.unmodifiable(_violations)` -> `List.of(_violations)`.
- observed: immutability expectation failed. Reverted.

## Cycle 7 (mid-loop, natural red): U9 — qualified trace rows

- discovery: the A1/A2 acceptance gate runs refused the refined spec:
  `ambiguous declared trace — behavior "U5" (FR-005) traces contract row
  "SessionPort" which declares 4 methods (save, load, list, delete) — the FR
  prose matches none of them`. The toolchain requires method-qualified traces
  for multi-method contract rows.
- test first: U9 group added (qualified `Row.method` traces resolve when
  `Row` is declared); observed red against the unmodified guard (dangling
  `AuthService.signIn` etc.).
- green: the trace resolver splits the qualifier — row part must be declared;
  the violation still names the full token. Spec traces qualified to the
  methods each FR actually exercises (signIn/save, currentSession/refresh,
  refreshNow, signOut/delete, save/load).
- suite: 18/18 guard tests; 48 full suite.

## Acceptance evidence (command-driven behaviors)

- A1 (gate accepts the refined spec; was exit-3 drift pre-refit):
  `zfa tdd plan 001-auth-port --project <sandbox>` -> exit 0, wrote the
  derived test list: `6 acceptance + 8 unit + 13 contract behaviors (27
  total)`; every route declared (no legacy-classifier fallbacks).
- A2 (strict routing): `zfa tdd plan 001-auth-port --project <sandbox>
  --strict-routing` -> exit 0, same 27-behavior derivation.
- A3 (semantic preservation): the frozen-topics list (16 keys distilled from
  the original FR-001..008 + v1 boundaries) is committed in the guard subject
  and asserted green by U7 — the refit cannot silently drop a topic.
- A4 (one corruption names exactly its element): the fixture corruption
  contract tests (pin/marker/trace/signature/entity — each asserts its named
  violation) plus the toolchain corroboration: corrupting the sandbox copy's
  pin to `legacy-0.9` -> `contract drift — template version "legacy-0.9" is
  not a known zuraffa template version (known: zuraffa-1.0). No test list was
  written.`

## Final state

- suite: `dart test` -> 48 passed (30 baseline untouched + 18 guard);
  `dart analyze` clean.
- machine-readable mutant matrix: `tdd/mutant-run.md` (4/4 KILLED).
