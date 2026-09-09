# Cycle Log: 004-ios-auth-adapter

Append only. Greenfield package (`packages/zuraffa_auth_ios`): every subject
started as a compiling stub (`throw UnimplementedError()`), so every
behavior's red is the honest phase-0 kind. Machine-readable mutant matrix:
`tdd/mutant-run.md`.

## Baseline

- scaffold: pubspec (same path graph + analyzer override as the Android
  adapter), analysis_options (lints/recommended), barrel.
- `dart pub get` resolves; `dart analyze` clean on the stubs; root suite
  untouched and green (48).
- `zfa tdd plan 004-ios-auth-adapter` -> exit 0 first run: `3 acceptance +
  10 unit + 9 contract behaviors (22 total)`, every route declared.

## Cycle 1 (phase 0, natural red): the suite observed red

- test: `packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart` (26
  tests) written first against a scripted fake channel.
- red: behaviors failed with `UnimplementedError` from the stubs (subjects
  absent); the passes are non-subject checks (pubspec path graph, channel
  default window). Analyzer clean.

## Cycle 2 (green): the implementation

- change: the six subjects implemented — channel envelope with the iOS
  taxonomy (FR-002: biometry_lockout recoverable, keychain_unavailable not) +
  FR-003 timeout; provider authorize/refresh mapping + IosAuthContext
  metadata + best-effort signOut; Keychain store with service prefix +
  per-write accessibility policy + policy validation at the write boundary
  (FR-008) + SessionPort contract compliance (FR-009); composition root that
  honors the injected timeout (FR-010 — the 003 review lesson applied by
  design).
- green: 25/25; `dart analyze` clean (package + root 48 green).

## Cycle 3 (mutant, U2): biometry_lockout misrouted

- mutant: the `biometry_lockout` case label typo'd out of the recoverable set.
- observed: targeted test failed (recoverable expected true, actual false).
  Reverted.

## Cycle 4 (mutant, U4): context metadata dropped

- mutant: the `_invoke` merge removed (the seam, not the call-site — the
  003 survived-injection lesson applied).
- observed: targeted test failed (bundleId/teamId absent from logged args).
  Reverted.

## Cycle 5 (mutant, U8): policy validation disabled

- mutant: the `_requireKnownPolicy()` call removed from `save`.
- observed: targeted test failed (invalid_policy no longer raised; the call
  reached the transport). Reverted.

## Final state

- package suite: 25 passed, 0 failed; `dart analyze` clean (package + root).
- root package: 48 passed (untouched).
- gates: `zfa tdd plan 004-ios-auth-adapter` exit 0; `--strict-routing`
  exit 0.
