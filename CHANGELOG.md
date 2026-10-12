# Changelog

## 1.1.1

- Dependency refresh for the whole family: `zuraffa` `^6.3.0` (app, platform) and
  `^6.2.2` (adapters) → `^7.0.0`, and `zuraffa_session` `^1.1.0` → `^1.2.1`, so the
  auth packages resolve alongside zuraffa 7.x consumers.
- The adapters' in-family constraints moved to `zuraffa_auth: ^1.1.1` and
  `zuraffa_auth_platform: ^1.0.1`.
- Republished `zuraffa_auth_platform` as 1.0.1 so the family resolves as a single
  graph (#17).

## 1.0.1

- `zuraffa_auth_platform`: `zuraffa: ^6.3.0` → `^7.0.0`, `zuraffa_auth: ^1.0.0`
  → `^1.1.1`.

Earlier releases are recorded in each package's own `CHANGELOG.md`.
