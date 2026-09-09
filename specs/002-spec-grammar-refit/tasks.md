# Tasks: 002-spec-grammar-refit

Grammar-only refit of `specs/001-auth-port/spec.md` to the `zuraffa-1.0`
template (issue #6) plus a durable Dart conformance guard. Execution order:
test-first conformance guard → spec refit (the implementation) → non-mutating
gate evidence → audit → PR.

## 1. Guard (test-first — the behaviors)

- [x] 1.1 **[TEST]** Write `test/spec_grammar_conformance_test.dart`: a
      `SpecConformance` subject + one focused group per grammar element
      (template pin, Type markers, resolvable traces, contract-row
      declarations, entity table, SC/Assumptions, semantic freeze), driven
      against the real `specs/001-auth-port/spec.md` on disk.
- [x] 1.2 **[TEST]** Observe the honest red: every group fails against the
      current legacy-grammar spec, naming the missing element.

## 2. Refit (the implementation — makes the guard green)

- [x] 2.1 Rewrite `specs/001-auth-port/spec.md` in the zuraffa-1.0 grammar:
      Template Version pin; prioritized user stories with Type-marked
      acceptance scenarios; FR-001..FR-008 preserved normatively with
      `traces:` lines; `## Layer Contracts` (AuthService, AuthProvider,
      SessionPort, composition root); 3-column Key Entities table;
      Success Criteria; Assumptions (the v1 out-of-scope bullets move here).
- [x] 2.2 **[TEST]** Guard green; full suite stays green (30 auth tests
      untouched); `dart analyze` clean.

## 3. Gate evidence (acceptance, non-mutating)

- [x] 3.1 `zfa tdd plan 001-auth-port --project <sandbox>` exits 0 and writes
      the derived test list in the sandbox copy.
- [x] 3.2 `zfa tdd plan 001-auth-port --project <sandbox> --strict-routing`
      exits 0 (declared routing, resolvable traces).
- [x] 3.3 Evidence recorded verbatim in `tdd/cycle-log.md`.

## 4. Audit + PR

- [x] 4.1 Deliberate-mutant check of the guard: corrupting one grammar
      element in a scratch copy makes exactly the matching group fail
      (SC-004).
- [x] 4.2 `tdd/verification.md` audit, verdict recorded.
- [x] 4.3 PR opens referencing issue #6 (`Closes #6`).
