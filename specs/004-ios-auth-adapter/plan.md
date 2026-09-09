# Plan: 004-ios-auth-adapter

**Branch**: `feat/ios-auth-adapter` | **Spec**: [spec.md](spec.md) | **Input**: issue #10

## Summary

`packages/zuraffa_auth_ios` — a pure-Dart iOS adapter: one injected channel
seam (`IosAuthChannel`), a Sign-in-with-Apple-shaped `AuthProvider`, a
Keychain-shaped `SessionPort` with a declared, validated accessibility
policy, and a composition root that honors the timeout knob (003 review
lesson applied by design).

## Technical Context

| Dimension | Decision |
| -- | -- |
| Language/stack | Dart (pure, no Flutter) — same interface-based style as the Android adapter |
| New package layout | `packages/zuraffa_auth_ios/`; same path-dep graph + analyzer override as 003 |
| iOS-specific logic | `IosKeychainPolicy` (declared `whenUnlocked` / `afterFirstUnlock` / `always`; invalid → typed `invalid_policy` at first write); every `secureWrite` carries the policy; iOS error taxonomy (biometry_lockout recoverable, keychain_unavailable not); `IosAuthContext` = bundleId + teamId |
| Protocol | `authorize` / `refreshCredential` / `revokeCredential` + `secureWrite` / `secureRead` / `secureKeys` / `secureDelete`; errors as `{'error': {'code','message'}}` or thrown transport failures; store keys under `zuraffa-auth.session.` |

## Constitution checks

- Typed errors only (no raw exceptions across the seam); SessionPort contract compliance (corrupt → signed-out).
- The composition root's timeout knob is functional from day one (verified end to end).

## Project structure

```
packages/zuraffa_auth_ios/
  pubspec.yaml analysis_options.yaml
  lib/zuraffa_auth_ios.dart
  lib/src/ios_auth_context.dart        # IosAuthContext (bundleId, teamId)
  lib/src/ios_auth_exception.dart      # IosAuthException
  lib/src/ios_keychain_policy.dart     # IosKeychainPolicy + known values
  lib/src/ios_auth_channel.dart        # seam + envelope + timeout
  lib/src/ios_credential_auth_provider.dart
  lib/src/ios_keychain_session_store.dart
  lib/src/register.dart
  test/ios_auth_adapter_test.dart      # A1-A3, U1-U10
```

## Risks

- Policy validation must fail at the WRITE boundary (not construction) per
  FR-008 — a store can be constructed with a policy that is only checked
  when used; tests pin that timing.
