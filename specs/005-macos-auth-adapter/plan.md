# Plan: 005-macos-auth-adapter

**Branch**: `feat/macos-auth-adapter` | **Spec**: [spec.md](spec.md) | **Input**: issue #13

## Summary

`packages/zuraffa_auth_macos` — a pure-Dart macOS adapter: one injected
channel seam (`MacosAuthChannel`), a LocalAuthentication-shaped `AuthProvider`,
a data-protection Keychain `SessionPort` with partition-scoped writes, and a
composition root that honors the timeout knob.

## Technical Context

| Dimension | Decision |
| -- | -- |
| Language/stack | Dart (pure, no Flutter) — same interface-based style as the android/ios adapters |
| macOS-specific logic | declared `dataProtection` flavor on every call (default true); partition-scoped writes (`partitions: [bundleId]`); macOS taxonomy (`interaction_not_allowed` recoverable, `entitlement_missing` not); `MacosAuthContext` = bundleId + teamId |
| Protocol | `authorize` / `refreshCredential` / `revokeCredential` + `secureWrite` / `secureRead` / `secureKeys` / `secureDelete`; errors as `{'error': {'code','message'}}` or thrown transport failures; store keys under `zuraffa-auth.session.` |
| Known duplication | the channel envelope mirrors android/ios until #12 (shared `zuraffa_auth_platform` core) — declared in the spec's Assumptions, not accidental |

## Constitution checks

- Typed errors only; SessionPort contract compliance (corrupt → signed-out).
- The composition root's timeout knob is functional from day one.

## Project structure

```
packages/zuraffa_auth_macos/
  pubspec.yaml analysis_options.yaml
  lib/zuraffa_auth_macos.dart
  lib/src/macos_auth_context.dart lib/src/macos_auth_exception.dart
  lib/src/macos_auth_channel.dart
  lib/src/macos_credential_auth_provider.dart
  lib/src/macos_keychain_session_store.dart
  lib/src/register.dart
  test/macos_auth_adapter_test.dart    # A1-A3, U1-U10
```

## Risks

- Third copy of the envelope — accepted deliberately and declared in the
  spec; the follow-up (#12) owns the extraction.
