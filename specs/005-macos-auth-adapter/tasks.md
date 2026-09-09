# Tasks: 005-macos-auth-adapter

macOS adapter package (`packages/zuraffa_auth_macos`) through the repo's TDD loop.

## 1. Scaffold + baseline hygiene

- [x] 1.1 Package scaffold; `dart pub get` resolves; `dart analyze` clean;
      root suite untouched (48).
- [x] 1.2 `zfa tdd plan` gates exit 0 (22 behaviors, all routes declared).

## 2. Suite (test-first — the behaviors)

- [x] 2.1 **[TEST]** `test/macos_auth_adapter_test.dart`: scripted channel +
      groups for U1 envelope, U2 taxonomy, U3 timeout, U4 signIn + context,
      U5 refresh, U6 best-effort signOut, U7 store round-trip, U8 flavor
      flags (dataProtection on every call + partition on writes), U9
      SessionPort compliance, U10 composition (+ timeout honored); journeys
      A1-A3.
- [x] 2.2 **[TEST]** Observe the honest red.

## 3. Implementation (green)

- [x] 3.1 Implement subjects to green; `dart analyze` clean; full re-run.

## 4. Evidence + audit + PR

- [x] 4.1 Deliberate-mutant sweep; matrix in `tdd/mutant-run.md`.
- [x] 4.2 `tdd/verification.md` audit, verdict recorded.
- [x] 4.3 Gates re-verified; PR opens referencing issue #13 (`Closes #13`).
