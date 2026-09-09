---
feature: 004-ios-auth-adapter
verdict: PASS
standard: .specify/extensions/tdd/templates/tdd-test-quality-rubric.md # rubric graded against (toolchain-level)
verified_at: 68894d0 # short SHA audited (fix commit; suite re-verified 25+48 green, gates exit 0)
behaviors: 22
proven: 22
likely: 0
test_after: 0
no_test: 0
not_applicable: 0
high_smells: 0
criteria_total: 10 # FR-001..FR-010
criteria_covered: 10
mutation_score: 100 # deliberate-mutant sweep 3/3 killed (tdd/mutant-run.md)
mutants_survived: 0
suite: 25 passed, 0 failed in packages/zuraffa_auth_ios (dart analyze clean); root package 48 passed (untouched)
toolchain_gates: "zfa tdd plan 004-ios-auth-adapter exit 0 (22 behaviors derived, all routes declared); --strict-routing exit 0"
real_device: "not applicable by design — the native embedder is out of scope; the channel is an injected seam exercised through a scripted fake. The typed contracts (AuthProvider, SessionPort) and the real root AuthService are exercised end to end over that seam."
---

# TDD Verification: 004-ios-auth-adapter — the iOS platform package

**Verdict: PASS.** All 22 behaviors (3 acceptance, 10 unit, 9 contract) are
PROVEN: the package is greenfield, so every behavior had an honest phase-0
red (the suite was written first against compiling stubs and the behavior
tests were observed failing with `UnimplementedError` before any
implementation existed). Three targeted mutants were injected after green and
killed 3/3.

## Test-first evidence

`test/ios_auth_adapter_test.dart` (26 tests) drives every subject through one
scripted fake channel. The red run is the phase-0 baseline; each cycle in
`tdd/cycle-log.md` maps behavior → red reason → green change.

## Requirement coverage

- FR-001 envelope → U1; FR-002 iOS taxonomy (no_credentials →
  invalid_credentials; user_cancelled/biometry_lockout recoverable;
  keychain_unavailable non-recoverable; unknown codes preserved;
  channel_error wrap) → U2 (mutant-killed); FR-003 timeout + default → U3;
  FR-004 signIn mapping + bundleId/teamId metadata → U4 (mutant-killed);
  FR-005 refresh → U5; FR-006 best-effort signOut → U6; FR-007 envelopes +
  per-write policy → U7; FR-008 policy validation at the write boundary → U8
  (mutant-killed, refused before the transport); FR-009 SessionPort
  compliance incl. the foreign-key filter → U9; FR-010 composition with the
  timeout knob honored end to end → U10.
- Contract behaviors contract:A1..A9 are proven by the same suite over the
  scripted channel.
- Acceptance: A1 authorize → persist (policy-carrying) → restore through the
  REAL root `AuthService`; A2 typed errors end to end; A3 restart survival —
  all green.

## Smells

None high. The policy check lives at the write boundary per FR-008 (a store
may be constructed with any policy; the first write refuses unknown values —
pinned by the test asserting the transport was never called).

## Verdict

PASS — no remediation pass required. Ready for PR (opens referencing
issue #10).
