# Workaround: federated-plugin-endorsement

- **Issue**: https://github.com/arrrrny/zuraffa_auth/issues/65
- **Discovered during**: `/package-example-build` (`REQ-11`) on `zuraffa_auth@8.0.0-dev.66` (`2c30e5c`)

## Why (Misfire & Root Cause)

`packages/zuraffa_auth/pubspec.yaml` declares:

```yaml
flutter:
  plugin:
    platforms:
      android:
        default_package: zuraffa_auth_android
      ios:
        default_package: zuraffa_auth_ios
      macos:
        default_package: zuraffa_auth_macos
```

However, `zuraffa_auth_android`, `zuraffa_auth_ios`, and `zuraffa_auth_macos` do
not declare `flutter.plugin.implements: zuraffa_auth` (they are pure-Dart
adapter packages). As a result, every `flutter` invocation (`pub get`,
`analyze`, `test`) emits repeated warnings:

```
Package zuraffa_auth:<os> references zuraffa_auth_<os>:<os> as the
default plugin, but the package does not exist, or is not a plugin package.
```

## What Changed

- No `lib/` or package `pubspec.yaml` files were modified (per
  `package-example-build` rules).
- The example verification suites in `packages/zuraffa_auth/example` and
  `packages/zuraffa_auth_firebase/example` wire the siblings directly via
  explicit `path:` dependencies so all tests execute cleanly offline despite
  the endorsement warnings.
- Inline comment added at the sibling wiring site in
  `packages/zuraffa_auth/example/pubspec.yaml`.

## Proper Implementation Plan

In `arrrrny/zuraffa_auth`, either:
1. Convert `zuraffa_auth_android`, `zuraffa_auth_ios`, and `zuraffa_auth_macos`
   to declare `flutter.plugin.implements: zuraffa_auth` (with matching
   `platforms.<os>.dartPluginClass` / plugin metadata), or
2. Remove the `default_package` endorsements from
   `packages/zuraffa_auth/pubspec.yaml` if they remain pure-Dart adapters.

## Exit Criteria

- `flutter test --concurrency=2` in `packages/zuraffa_auth/example` prints zero
  `references ... as the default plugin` warnings.
- Remove this `.workarounds/federated-plugin-endorsement/` entry and the inline
  `WORKAROUND(federated-plugin-endorsement)` comment.
