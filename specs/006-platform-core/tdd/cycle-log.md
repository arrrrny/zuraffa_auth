# Cycle Log: 006-platform-core

Append only. Greenfield core package: every behavior's red is the honest
phase-0 kind (suite written first against a compiling stub). Machine-readable
mutant matrix: `tdd/mutant-run.md`.

## Baseline

- scaffold: federated-monorepo template pubspec (hosted `zuraffa ^6.2.2` +
  `zuraffa_auth ^1.0.0`, sibling path override stripped on publish).
- `dart pub get` resolves; `dart analyze` clean on the stub.
- `zfa tdd plan 006-platform-core` -> exit 0 first run: `3 acceptance + 6
  unit + 1 contract behaviors (10 total)`, every route declared.

## Cycle 1 (phase 0, natural red)

- test: `packages/zuraffa_auth_platform/test/platform_auth_envelope_test.dart`
  (11 tests) written first: decode, verbatim unknown codes, no_credentials
  default, data-driven recoverable sets, channel_error/malformed_response,
  timeout, already-typed passthrough, declared contract.
- red: 10 failed with `UnimplementedError` (machinery absent); the 1 pass is
  a non-subject check (the default-window value, readable off the stub).

## Cycle 2 (green): the implementation

- change: `platformAuthCall` machinery implemented as `PlatformAuthEnvelope`
  — decode, adapter-injected exception factory, sentinel-based timeout
  conversion, `channel_error` wrap, `malformed_response` guard, core
  `no_credentials` → `invalid_credentials` default before the adapter's
  mapper.
- green: 11/11; analyzer clean.
- note: the first implementation sniffed adapter-typed exceptions via
  `runtimeType` strings — replaced (pre-PR, on this cycle) with a private
  `_EnvelopeTimeout` sentinel and typed rethrow, matching the adapters' old
  `on XxxAuthException { rethrow; }` shape without the fragility.

## Cycle 3 (green): the adapter migration

- change: the three `*_auth_channel.dart` files slimmed to constructor +
  recoverable set + delegation; adapter pubspecs gain
  `zuraffa_auth_platform: ^1.0.0` (+ sibling path override for local dev).
- green: android 24, ios 25, macos 26 — every adapter test file
  **byte-for-byte unchanged** (`git diff master -- packages/*/test/` empty);
  analyzers clean everywhere; the root-era auth suite stays 48 green.

## Cycle 4 (mutant, U3): no_credentials misrouted

- mutant: the core default's case label typo'd out.
- observed: targeted test failed (AuthException expected, adapter type
  arrived). Reverted.

## Cycle 5 (mutant, U6): timeout mapped non-recoverable

- mutant: the sentinel conversion built `channel_error` instead of
  `timeout`.
- observed: targeted test failed (code/recoverable mismatch). Reverted.

## Final state

- platform core 11, android 24, ios 25, macos 26 — all green, analyzers
  clean.
- gates: `zfa tdd plan 006-platform-core` exit 0; `--strict-routing` exit 0.
