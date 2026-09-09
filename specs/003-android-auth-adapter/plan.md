# Plan: 003-android-auth-adapter

**Branch**: `feat/android-auth-adapter` | **Spec**: [spec.md](spec.md) | **Input**: issue #8

## Summary

`packages/zuraffa_auth_android` — a pure-Dart Android adapter for
`zuraffa_auth`: one injected channel seam (`AndroidAuthChannel`), a
Credential-Manager-shaped `AuthProvider`, an EncryptedSharedPreferences-shaped
`SessionPort`, and a composition root.

## Technical Context

| Dimension | Decision |
| -- | -- |
| Language/stack | Dart (pure, no Flutter) — platform packages stay in the ecosystem's interface-based style; the channel is injected |
| New package layout | `packages/zuraffa_auth_android/` with its own pubspec; path deps `zuraffa_auth` (`../../`), `zuraffa_session` + `zuraffa` (`../../../`), `analyzer` override (same graph constraint as root — issue #1 precedent) |
| Test runner | `dart test` (same Dart profile; commands run inside the package dir) |
| New dependencies | none beyond the path deps; tests use hand-rolled scripted fakes |
| Protocol | `getCredential` / `refreshCredential` / `revokeCredential` + `secureWrite` / `secureRead` / `secureKeys` / `secureDelete`; errors arrive as `{'error': {'code', 'message'}}` payloads or thrown non-typed exceptions (`channel_error`); store keys under `auth-session:` |

## Constitution checks

- **Interface-based, transport-agnostic**: the Flutter/pigeon/FFI wiring is deliberately out of scope — hosts inject the channel; nothing here imports Flutter.
- **Typed errors only**: every failure mode lands in the FR-002 taxonomy with explicit recoverability.
- **SessionPort contract compliance**: corrupt → signed-out (the port's documented FR), list skips unreadable, delete reports removal.

## Project structure

```
packages/zuraffa_auth_android/
  pubspec.yaml analysis_options.yaml
  lib/zuraffa_auth_android.dart          # barrel
  lib/src/android_auth_context.dart      # AndroidAuthContext
  lib/src/android_auth_exception.dart    # AndroidAuthException
  lib/src/android_auth_channel.dart      # seam + envelope + timeout
  lib/src/android_credential_auth_provider.dart
  lib/src/android_secure_session_store.dart
  lib/src/register.dart                  # registerAndroidAuthDependencies
  test/android_auth_adapter_test.dart    # the behavior suite (A1-A3, U1-U9)
```

## Risks

- Duplicating the zuraffa/zuraffa_session version-solve conflict in the new
  package graph — mitigated by the same `dependency_overrides` pattern the
  root uses (proven by `dart pub get` in the loop's baseline step).
- The scripted channel must be the ONLY transport assumption — tests inject
  the seam function; nothing imports Flutter or `dart:io` channel machinery.
