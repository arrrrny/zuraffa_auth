# Tasks: 006-platform-core

Shared envelope core (`packages/zuraffa_auth_platform`) through the repo's
TDD loop (issue #12).

## 1. Scaffold + baseline

- [x] 1.1 Core package scaffold on the federated-monorepo template; pub get
      resolves; analyzer clean.
- [x] 1.2 `zfa tdd plan` gates exit 0 (10 behaviors, all routes declared).

## 2. Core suite (test-first)

- [x] 2.1 **[TEST]** `test/platform_auth_envelope_test.dart`: U1 decode, U2
      verbatim unknown codes, U3 no_credentials default, U4 data-driven
      recoverable sets, U5 channel_error/malformed_response, U6 timeout,
      U7 already-typed passthrough, contract:A1.
- [x] 2.2 **[TEST]** Honest red observed (10 UnimplementedError failures).

## 3. Implementation + adapter migration

- [x] 3.1 Implement the envelope to green (11/11).
- [x] 3.2 Slim the three adapter channels to delegation + recoverable sets;
      adapter pubspecs gain the platform dep; **no adapter test file
      edited**; all four suites green (11 + 24 + 25 + 26).

## 4. Evidence + audit + PR

- [x] 4.1 Deliberate-mutant sweep on the core; matrix in `tdd/mutant-run.md`.
- [x] 4.2 `tdd/verification.md` audit, verdict recorded.
- [x] 4.3 PR opens referencing issue #12 (`Closes #12`).
