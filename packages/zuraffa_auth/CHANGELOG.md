## 8.0.0-dev.72 - 2026-12-30

Release 8.0.0-dev.72: core/codegen 8.0.0-dev.72, zorphy 3.11.8, zuraffa_ci 1.5.13, mutation_test 2.0.11, mutation_gate 0.20.2

## 8.0.0-dev.70 - 2026-12-28

Mono-version alignment to 8.0.0-dev.70 (zuraffa_core ^8.0.0-dev.70, zorphy 3.11.7, zuraffa_ci 1.5.12, mutation_gate 0.20.1, mutation_test 2.0.9).

## 8.0.0-dev.66 - 2026-12-25

8.0.0-dev.66 train line (core/codegen/zuraffa/flutter dev.66), zorphy 3.11.4, mutation_gate 0.19.0, mutation_test 2.0.7, zuraffa_ci 1.5.8.

## 8.0.0-dev.63 - 2026-12-23

dev.63 release: zorphy 3.11.2, zuraffa_ci 1.5.7, mutation_test 2.0.5, mutation_gate 0.18.7

## 8.0.0-dev.61 - 2026-12-23

dev.61 release: zorphy 3.11.1, zuraffa_ci 1.5.5, mutation_test 2.0.4, mutation_gate 0.18.6

## 8.0.0-dev.60 - 2026-12-22

dev.60 release: zorphy 3.11.0, zuraffa_ci 1.5.4, mutation_test 2.0.3, mutation_gate 0.18.5

## 8.0.0-dev.59 - 2026-12-21

- Release the `zuraffa_session 8.0.0-dev.58` API: `SessionSnapshot.fromTrusted` / `SessionMeta.fromTrusted` (the #45 fix) are published, so consumers resolving the dev.58 session train compile again (#48).

## 8.0.0-dev.58 - 2026-12-21

- Mono-version fleet alignment to 8.0.0-dev.58; internal dependencies refreshed; xml override 7.1.0.

## 8.0.0-dev.47 - 2026-12-17

8.0.0-dev.47: zorphy 3.9.6 line alignment

## 8.0.0-dev.46 - 2026-12-17

8.0.0-dev.46: carry the closed-upstream fix #2156 so locked consumers can proceed

## 8.0.0-dev.45 - 2026-12-17

Zuraffa 8.0.0-dev.45: zorphy ^3.9.5, zuraffa_core ^8.0.0-dev.45

## 7.6.1 - 2026-11-20

- Fleet alignment to 7.6.1 and pub.dev 160/160 pana compliance.

# Changelog

## 7.3.2 - 2026-10-31

Mono-version fleet alignment to 7.3.2: outbound send port lands in zuraffa_intents (shareText/shareFiles behind ShareIntentService); the whole family ships at one version.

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

- **First published release** of the typed authentication layer for the
  Zuraffa ecosystem (issue #1, publish-ready template alignment).
- **Pure-Dart `AuthService`** (FR core): pluggable `AuthProvider`
  adapters behind a single port, typed `AuthException` vocabulary,
  sign-in / sign-out / restore, current-session access with automatic
  token refresh.
- **Session persistence via zuraffa_session** (`FileSessionStore`): an
  authenticated app restarts still signed in.
- **Federated platform adapters**: `zuraffa_auth_android`
  (Credential-Manager-shaped provider + encrypted session store),
  `zuraffa_auth_ios` (Apple-authorization provider + Keychain store
  with declared accessibility policy), `zuraffa_auth_macos`
  (local-authorization provider + data-protection Keychain store with
  partition-scoped writes) — each over one injected channel seam,
  pure Dart with a documented native embedder protocol.
- **Built on the published `zuraffa` framework (^6.2.2)**: no local
  path checkouts, no analyzer overrides.
- **zfa TDD discipline**: 5 specs (auth-port, grammar refit, android /
  iOS / macOS adapters) all verified PASS, 48 behaviors green.
