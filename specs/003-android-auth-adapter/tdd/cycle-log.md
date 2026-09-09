# Cycle Log: 003-android-auth-adapter

Append only. Greenfield package (`packages/zuraffa_auth_android`): every
subject started as a compiling stub (`throw UnimplementedError()`), so every
behavior's red is the honest phase-0 kind — the test existed and failed for
the right reason before the implementation existed. Machine-readable mutant
matrix: `tdd/mutant-run.md`.

## Baseline

- scaffold: pubspec (path deps `zuraffa_auth` `../../`, `zuraffa_session` +
  `zuraffa` `../../../`, `analyzer` override — the issue-#1 graph constraint
  applies to the new package graph too), analysis_options (lints/recommended),
  barrel.
- `dart pub get` resolves; `dart analyze` clean on the empty scaffold; root
  suite untouched and green (48).
- `zfa tdd plan 003-android-auth-adapter` -> exit 0 first run: `3 acceptance +
  9 unit + 9 contract behaviors (21 total)`, every route declared (no legacy
  fallback).

## Cycle 1 (phase 0, natural red): the suite observed red

- test: `packages/zuraffa_auth_android/test/android_auth_adapter_test.dart`
  (24 tests) written first against a scripted fake channel
  (`_ScriptedChannel`: records calls/args, replays payloads, errors,
  latencies).
- red: 21 failed / 2 passed — every spec behavior failed with
  `UnimplementedError` from its stub (the subjects did not exist); the 2
  passes are non-subject checks (pubspec path graph, channel default window —
  a value-holder assertion, not a behavior). Analyzer clean.

## Cycle 2 (green): the implementation

- change: the five subjects implemented (channel envelope + FR-002 taxonomy +
  FR-003 timeout; provider signIn/refresh mapping + context metadata +
  best-effort signOut; store JSON envelopes + SessionPort contract compliance;
  composition root with the typed `channel_not_wired` default).
- green: 23/23 (one count changed: a const-usage hygiene test merged);
  `dart analyze` clean in the package; root suite 48 green.

## Cycle 3 (mutant, U2): user_cancelled misrouted

- mutant: the `user_cancelled` case label typo'd out of the recoverable set.
- observed: `--plain-name "user_cancelled and api_unavailable are recoverable"`
  failed (recoverable expected true, actual false). Reverted.

## Cycle 4 (mutant, U4): context metadata dropped

- mutant (first injection): the signIn call-site merge removed — SURVIVED,
  because `_invoke` merges `_contextArgs` itself, so the request still carried
  the metadata (the mutant removed a duplication, not the feature). Recorded
  honestly and re-injected at the real seam.
- mutant (second injection): the `_invoke` merge removed.
- observed: `--plain-name "every request carries the identifier"` failed
  (packageName/signatureHash absent from the logged args). Reverted.

## Cycle 5 (mutant, U8): corrupt payload crashes load

- mutant: the store's load try/catch removed (contract-mandated
  corrupt→signed-out dropped).
- observed: `--plain-name "a corrupted stored payload reads as signed-out"`
  failed with FormatException. Reverted.

## Final state

- package suite: 23 passed, 0 failed; `dart analyze` clean (package + root).
- root package: 48 passed (untouched).
- gates: `zfa tdd plan 003-android-auth-adapter` exit 0 (fresh run over the
  final spec); `--strict-routing` exit 0.
