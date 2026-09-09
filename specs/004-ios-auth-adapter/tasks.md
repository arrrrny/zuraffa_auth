# Tasks: 004-ios-auth-adapter

iOS adapter package (`packages/zuraffa_auth_ios`) through the repo's TDD loop.

## 1. Scaffold + baseline hygiene

- [x] 1.1 Package scaffold (pubspec/analysis_options/barrel); `dart pub get`
      resolves; `dart analyze` clean; root suite untouched (48).
- [x] 1.2 `zfa tdd plan` gates exit 0 (done at specify: 22 behaviors, all
      routes declared).

## 2. Suite (test-first — the behaviors)

- [x] 2.1 **[TEST]** `test/ios_auth_adapter_test.dart`: scripted channel +
      groups for U1 envelope, U2 taxonomy, U3 timeout, U4 signIn + context,
      U5 refresh, U6 best-effort signOut, U7 store round-trip + policy on
      writes, U8 policy validation, U9 SessionPort compliance, U10
      composition (+ timeout honored end to end); journeys A1-A3.
- [x] 2.2 **[TEST]** Observe the honest red.

## 3. Implementation (green)

- [x] 3.1 Implement subjects to green; `dart analyze` clean; full re-run.

## 4. Evidence + audit + PR

- [x] 4.1 Deliberate-mutant sweep; matrix in `tdd/mutant-run.md`.
- [x] 4.2 `tdd/verification.md` audit, verdict recorded.
- [x] 4.3 Gates re-verified; PR opens referencing issue #10 (`Closes #10`).
