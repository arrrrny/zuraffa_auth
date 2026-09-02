---
feature: 001-auth-port
verdict: PASS
standard: .specify/extensions/tdd/templates/tdd-test-quality-rubric.md # rubric graded against (toolchain-level)
verified_at: 25e5384 # short SHA audited (the feature's TDD commit)
behaviors: 18
proven: 18
likely: 0
test_after: 0
no_test: 0
not_applicable: 0
high_smells: 0
criteria_total: 8
criteria_covered: 8
mutation_score: 100 # scope: lib/src/auth_service.dart + the generated AuthSession serializers; deliberate-mutant sweep (18/18 killed) — see tooling note
mutants_survived: 0
suite: 30 passed, 0 failed (12 baseline + 18 additive); dart analyze clean
real_device: "not applicable — pure-Dart service; providers are exercised through deterministic scripted fakes, persistence through SessionPort (in-memory + seeded shape-mismatch stores); no platform channel is involved"
---

# TDD Verification: 001-auth-port — the typed authentication service suite

**Verdict: PASS.** Every one of the 18 behaviors is `PROVEN` with an
observed-failing test first (deliberate-mutant protocol, spec
`001-method-channel-port` precedent), all 8 FRs are covered end-to-end through
the service's real public API, and the deliberate-mutant sweep killed 18/18
injected mutants with zero survivors. The suite is additive: the shipped
11-test suite plus init's bootstrap smoke test remain untouched and green
(30 passed total).

## Test-first evidence

The service shipped implemented, so no cycle could produce an honest
no-implementation red. Each behavior's red is therefore established the way
the repo's brownfield spec `001-method-channel-port` did: the test is written
first and observed green on the clean tree, then a deliberate mutant is
injected into the subject, the targeted test is observed failing through the
profile's single command, and the mutant is reverted with byte-for-byte
verification (`git checkout --` + content comparison). All 18 injections,
observations, and reverts are recorded per-cycle in `tdd/cycle-log.md` and as
a machine-readable matrix in `tdd/mutant-run.md`. The runner refuses to
proceed if a baseline test fails on the clean tree, if a mutant's anchor is
not unique in its file, or if a revert drifts — the matrix is trustworthy by
construction, not by assertion.

## Coverage against the criteria

- **FR-001 (provider plugin contract)** — covered by the shipped suite and
  explicitly out of this feature's additive scope; the spec records the
  demarcation. No gap.
- **FR-002 (lazy auto-refresh)** — U1 (forced refresh persists the fresh
  token), U2 (inclusive window boundary), U3 (null-expiry escape), U15
  (refresh stamps `updatedAt`). Pinned end-to-end through `currentSession`
  and `refreshNow`.
- **FR-003 (typed refresh failures)** — U4/U5 (`refresh_failed` propagated
  through both refresh entries), U6 (`unknown_provider` when the session's
  provider vanished). No silent fallback to a stale token survives any
  mutant.
- **FR-004 (best-effort sign-out)** — U7 (revoke failure swallowed, session
  still cleared), U8 (missing provider skips the revoke, still clears).
- **FR-005 (persistence semantics)** — U9 (in-memory default), U10
  (per-instance isolation), U11 (re-sign-in replacement), U12 (missing
  `authJson` entry reads signed-out), U13 (corrupted payload surfaces the
  decode error — documented raw contract, flagged in the spec's out-of-scope
  for typed hardening).
- **FR-006 (canonical identity mapping)** — U14 (`auth-<providerId>-<subject>`
  id, displayName fallback), U15 (clock-stamped timestamps across refresh).
- **FR-007 (entity contracts)** — U16 (full-field JSON round-trip), U17
  (copyWith selectivity + field-based equality).
- **FR-008 (composition root)** — U18 (`registerAuthDependencies` lazy
  singleton identity).

## Quality notes

- The suite exercises the real public API only — no private-members, no
  generated-file reach-ins from tests. The two generated-file mutants
  (U16/U17) are injected by the matrix runner into the subjects the round-trip
  and equality contracts own; the tests themselves stay on the public surface.
- Persistence is exercised through the `SessionPort` seam (in-memory fake +
  seeded shape-mismatch stores), matching how production wires
  `FileSessionStore`; no test touches the filesystem, so the suite is
  hermetic under `dart_test.yaml`'s 30s timeout.
- Known smell count: 0 high-severity. U13 documents current (raw) behavior
  rather than an aspirational contract; the spec marks typed hardening as
  out-of-scope v1 so the test's verdict is not load-bearing for a promise the
  code does not make.

## Tooling note (mutation scope)

The mutation score reflects the deliberate-mutant sweep (18/18 killed) over
`lib/src/auth_service.dart` and the generated `AuthSession` serializers — the
feature's full subject surface. The `mutation_test` dev_dependency is pinned
at `^1.8.0` (this feature's baseline raised the init-generated `^1.0.0`) so a
future `zfa tdd verify` run composes with the toolchain's v1.8.0+ report
parser; automating the sweep through it is follow-up work, not a gap in this
audit.
