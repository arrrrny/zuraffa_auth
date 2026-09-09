# Tasks: 003-android-auth-adapter

Android adapter package (`packages/zuraffa_auth_android`) delivered through
the repo's TDD loop. Execution order: scaffold + green baseline → test-first
suite (red) → implementation (green) → contract-behavior mapping → evidence
audit → PR.

## 1. Scaffold + baseline hygiene

- [x] 1.1 Create `packages/zuraffa_auth_android/`: pubspec (path deps +
      overrides per plan), analysis_options, barrel, empty subject files.
- [x] 1.2 `dart pub get` in the package resolves; `dart analyze` clean on the
      scaffold; root suite untouched (48) and green.

## 2. Suite (test-first — the behaviors)

- [x] 2.1 **[TEST]** `test/android_auth_adapter_test.dart`: scripted fake
      channel + groups for U1 envelope decode, U2 error taxonomy, U3 timeout,
      U4 signIn mapping + context metadata, U5 refresh, U6 best-effort
      signOut, U7 store round-trip, U8 SessionPort contract compliance
      (corrupt→null, list skips, delete bool), U9 composition; acceptance
      journeys A1 (sign-in→persist→restore), A2 (typed errors end-to-end),
      A3 (restart).
- [x] 2.2 **[TEST]** Observe the honest red: every group fails (subjects
      absent) for the right reason.

## 3. Implementation (green)

- [x] 3.1 Implement the subjects until the suite is green: channel envelope
      with the FR-002 taxonomy + FR-003 timeout; provider mapping (FR-004/005)
      and best-effort signOut (FR-006); store envelopes + contract compliance
      (FR-007/008); composition root (FR-009).
- [x] 3.2 **[TEST]** Suite green; `dart analyze` clean; full-suite re-run
      (package + root).

## 4. Evidence + audit + PR

- [x] 4.1 Deliberate-mutant sweep over any green-first behavior; matrix in
      `tdd/mutant-run.md`.
- [x] 4.2 `tdd/verification.md` audit, verdict recorded.
- [x] 4.3 Gates re-run from a fresh sandbox (`plan` + `--strict-routing`,
      exit 0); PR opens referencing issue #8 (`Closes #8`).
