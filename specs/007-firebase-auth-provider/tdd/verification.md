# TDD Verification — 007-firebase-auth-provider

## Cycle log

Behaviors were driven red-first (tasks 1.1–1.3):

- `packages/zuraffa_auth/test/firebase_auth_provider_test.dart` — honest red:
  `dart test test/firebase_auth_provider_test.dart` →
  `00:00 +0 -1: Some tests failed.` — `loading test/firebase_auth_provider_test.dart`
  (the subjects — `FirebaseAuthProvider`, `FirebaseAuthGateway`,
  `FirebaseAuthException`, `CredentialStreamProvider` — did not exist).
- `packages/zuraffa_auth_firebase/test/firebase_auth_channel_test.dart` —
  honest red: `flutter test` →
  `00:00 +0 -1: Some tests failed.` —
  `loading test/firebase_auth_channel_test.dart` (the channel, plugins
  gateway, and register did not exist).

Two test-defect fixups during the green loop (no production semantics
changed): a `late` gateway fixture without a top-level `setUp`
(`LateInitializationError`), two journey assertions that miscounted the
sign-in's own gateway call, replay state that was re-created per getter call
instead of living on the provider, and the channel test's error payload
moved to the data channel where the protocol carries it.

## Green evidence

- `packages/zuraffa_auth` (pure Dart): `dart analyze lib test` →
  `No issues found!`; `dart test -j 2` →
  `00:00 +64: All tests passed!` (48 pre-existing + 16 new).
- `packages/zuraffa_auth_firebase` (federated, flutter):
  `flutter analyze` → `No issues found!`; `flutter test --concurrency=2` →
  `00:00 +16: All tests passed!`.
- `packages/zuraffa_auth_platform` gained the additive `ChannelListen`
  typedef only; its behavior surface is untouched.

## Coverage → FR map

- FR-001/002 (dispatch + kinds/ids): `method dispatch + payload mapping`
  group, 6 tests.
- FR-003/004 (credential stream semantics): `credential stream` group, 5
  tests.
- FR-005/006 (token lifecycle, best-effort signOut): `token lifecycle`
  group, 3 tests.
- FR-007 (in-memory seam): the fake gateway itself; exercised by every
  provider test.
- FR-008 (envelope + taxonomy + composition): `zuraffa_auth_firebase` suite,
  16 tests over the scripted seams (recoverable set, `no_credentials` →
  `invalid_credentials`, verbatim unknown codes, timeout, stream typing,
  plugin-code normalization, register wired/unwired).
- FR-009 (restore + auto-refresh): `restore + auto-refresh journey` group,
  2 tests through `AuthService`/zuraffa_session.

## Verdict

Green: all acceptance scenarios (1–4) covered by the two suites; no live
Firebase project needed anywhere.
