# Plan: 006-platform-core

**Branch**: `feat/platform-core` | **Spec**: [spec.md](spec.md) | **Input**: issue #12

## Summary

`packages/zuraffa_auth_platform` — the shared channel-envelope core: the
decode/typed-error/timeout machinery the three platform adapters duplicated,
with each adapter's taxonomy reduced to a pure recoverable-code set. The
android/ios/macos channels become thin delegates; their public suites prove
the migration changed no behavior.

## Technical Context

| Dimension | Decision |
| -- | -- |
| Package | `packages/zuraffa_auth_platform` (federated-monorepo template: hosted constraints, sibling path override stripped on publish) |
| API | `PlatformAuthEnvelope.call` + `ChannelInvoke` / `PlatformExceptionFactory` / `PlatformErrorMapper` typedefs |
| Inversion | the core builds NO exception type of its own — the calling adapter injects its factory, so `AndroidAuthException`/`IosAuthException`/`MacosAuthException` stay the thrown types (public API unchanged) |
| Common mapping | `no_credentials` → `AuthException('invalid_credentials', nativeMessage)` lives in the core; adapter taxonomies are data (`recoverableCodes` sets) |
| Timeout | the envelope's own window uses a private sentinel, converted to the adapter's typed recoverable `timeout` (no runtimeType sniffing) |

## Constitution checks

- **No behavior change**: no adapter test file may be edited (FR-006) — the
  four existing suites are the regression proof.
- **Typed errors only**: the machinery never lets a raw exception escape.

## Project structure

```
packages/zuraffa_auth_platform/
  pubspec.yaml analysis_options.yaml
  lib/zuraffa_auth_platform.dart
  lib/src/platform_auth_envelope.dart
  test/platform_auth_envelope_test.dart   # U1-U7 + contract:A1
packages/zuraffa_auth_{android,ios,macos}/
  pubspec.yaml                            # + zuraffa_auth_platform dep
  lib/src/*_auth_channel.dart             # slimmed to delegation + data
```

## Risks

- The adapters' behavioral equivalence rests on the unchanged suites —
  verified by `git diff master -- packages/*/test/` being empty.
