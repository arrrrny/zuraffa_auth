---
feature: 006-platform-core
verdict: PASS
standard: .specify/extensions/tdd/templates/tdd-test-quality-rubric.md # rubric graded against (toolchain-level)
verified_at: 993f0b5 # short SHA audited (fix commit; suites re-verified 11+24+25+26 green, gates exit 0)
behaviors: 10
proven: 10
likely: 0
test_after: 0
no_test: 0
not_applicable: 0
high_smells: 0
criteria_total: 6 # FR-001..FR-006
criteria_covered: 6
mutation_score: 100 # deliberate-mutant sweep 2/2 killed on the new machinery (tdd/mutant-run.md)
mutants_survived: 0
suite: platform core 11 passed; android 24; ios 25; macos 26 — all green, analyzers clean; adapter test files byte-for-byte unchanged
toolchain_gates: "zfa tdd plan 006-platform-core exit 0 (10 behaviors derived, all routes declared); --strict-routing exit 0 (re-verified after the Cycle 6 trace correction; sibling specs 003/004/005 strict-audited clean too)"
real_device: "not applicable — pure-Dart envelope machinery over an injected seam; no platform channel is involved"
---

# TDD Verification: 006-platform-core — the shared channel envelope

**Verdict: PASS.** All 10 behaviors (3 acceptance, 6 unit, 1 contract) are
PROVEN: the core is greenfield with an honest phase-0 red (10 UnimplementedError
failures observed before the machinery existed), two targeted mutants were
killed 2/2, and the decisive acceptance — **no behavior change in any
adapter** — is structural: all three adapter suites pass with their test
files byte-for-byte unchanged (`git diff master -- packages/*/test/` empty).

## Test-first evidence

`test/platform_auth_envelope_test.dart` (11 tests) drives every machinery
path directly through an adapter-shaped fake (its own exception type, an
android-style recoverable set). The red run is the phase-0 baseline; cycles
in `tdd/cycle-log.md` map behavior → red reason → green change, including
the pre-PR replacement of a fragile runtimeType-sniffing check with a
private sentinel (recorded, not hidden).

## Requirement coverage

- FR-001 machinery paths → U1 (decode), U5 (channel_error/malformed_response),
  U6 (timeout + default window); FR-002 adapter-injected typing → the
  `_FakeAdapterException` factory asserted in every failure test + U7
  (already-typed passthrough); FR-003 common no_credentials mapping → U3
  (mutant-killed); FR-004 data-driven taxonomies → U4 + U2 (verbatim
  unknown codes); FR-005 slimmed channels keeping public surface → the three
  untouched suites; FR-006 dependency convention + untouched tests → the
  pubspec diffs and the empty test diff.
- Acceptance: A1 core suite green; A2 four suites green unchanged; A3 the
  adapter channels now ARE "constructor plus a recoverable set" (SC-004).

## Smells

None high. The exception-inversion design (adapter-injected factory) is the
cost of the no-public-API-change constraint and is documented in the core's
doc comments.

## Verdict

PASS — no remediation pass required. Ready for PR (closes issue #12).
