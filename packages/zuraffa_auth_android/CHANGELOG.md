# Changelog

## 1.1.1

- `zuraffa` constraint raised to `^7.0.0` and `zuraffa_session` to `^1.2.1`, so
  the package resolves alongside zuraffa 7.x consumers.
- In-family constraints realigned (`zuraffa_auth: ^1.1.1`,
  `zuraffa_auth_platform: ^1.0.1`).

## 1.1.0

- **Session layer renamed**: `zikzak_session` →
  [`zuraffa_session`](https://pub.dev/packages/zuraffa_session) (^1.1.0) —
  same API, new pub.dev identity aligned with the Zuraffa fleet.
- `zuraffa` constraint synced to `^6.2.2`.

## 1.0.0

- First published release; android implementation of
  `zuraffa_auth` over one injected channel seam (pure Dart, documented
  native embedder protocol).
- Depends on the published `zuraffa_auth` (^1.0.0), `zuraffa` (^6.2.2),
  and `zuraffa_session` (^0.2.0).
- Spec `003-android-auth-adapter` verified PASS under the zfa TDD discipline.
