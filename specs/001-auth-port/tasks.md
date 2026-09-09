# Tasks: 001-auth-port

Brownfield gap coverage. The service shipped with `1d5bc4c` (11 tests over
sign-in/restore/refresh/sign-out happy paths); this feature pins the rest.
Execution order follows the repo's TDD loop: baseline hygiene → spec + test
list → per-cycle red/green/refactor → evidence audit → PR.

## 1. Baseline hygiene (prerequisite fixes)

- [x] 1.1 Restore dependency resolution: `zuraffa_session` (path) declares
      hosted `zuraffa: ^6.0.0` while this package declares
      `zuraffa: path: ../zuraffa` — the two sources cannot version-solve.
      Unified via `dependency_overrides` on the local path checkout.
- [x] 1.2 Run `zfa tdd init` (Dart mode): profile, `dart_test.yaml`,
      bootstrap smoke test, dev_dependencies (`coverage`, `mutation_test`).
- [x] 1.3 Pin `mutation_test` to `^1.8.0` (the wired `MutationVerifier` in
      the zfa toolchain parses mutation_test v1.8.0+ report formats; the
      init-generated `^1.0.0` pin predates them).
- [x] 1.4 Repair the generated profile's command bullets (stray trailing
      quotes; single-test bullet aligned to `--plain-name`).
- [x] 1.5 Green baseline confirmed: 12/12 (11 shipped + bootstrap smoke),
      `dart analyze` clean.

## 2. Spec + test list

- [x] 2.1 Write `specs/001-auth-port/spec.md` (8 FRs over the untested
      surface; FR-001 explicitly scoped out as already pinned).
- [x] 2.2 Derive `specs/001-auth-port/tdd/test-list.md` — 18 inner-loop
      behaviors (U1–U18), 6-col extension dialect, traces to FRs.

## 3. Cycles

- [x] 3.1 U1–U6 forced + failed refresh (FR-002, FR-003)
- [x] 3.2 U7–U8 best-effort sign-out (FR-004)
- [x] 3.3 U9–U13 persistence + default store (FR-005)
- [x] 3.4 U14–U15 canonical identity mapping (FR-006)
- [x] 3.5 U16–U17 entity contracts (FR-007)
- [x] 3.6 U18 composition root (FR-008)
- [x] 3.7 Deliberate-mutant sweep over all 18 behaviors — 18/18 KILLED,
      0 SURVIVED (`tdd/mutant-run.md`; runner:
      `scripts/mutant_matrix_auth.py` in the agent workspace, protocol in
      the cycle log).

## 4. Evidence audit

- [x] 4.1 `tdd/cycle-log.md` — 18 cycles, honest-red protocol recorded.
- [x] 4.2 `tdd/mutant-run.md` — machine-readable matrix.
- [x] 4.3 `tdd/verification.md` — rubric audit, verdict PASS.
- [x] 4.4 Misfires filed as GitHub issues; PR opens referencing them.
