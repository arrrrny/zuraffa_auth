# Coverage policy

The workspace's line-coverage gate is `scripts/check_coverage.sh`, run by the
`Coverage` step of `.github/workflows/ci.yml` and by `sip run coverage`
(`scripts.yaml`). It measures each member separately: `zci coverage` checks ONE
package's own `lib/`, so there is nothing to measure from the workspace root.

## The rule

- Every workspace member (the root `pubspec.yaml` `workspace:` list, nested
  members included) has exactly one line in `coverage-floor.txt`: a numeric
  floor, or `exempt` with a reason. Members are keyed by their path under
  `packages/` (`zuraffa_auth`, `zuraffa_auth/example`).
- A floor is the member's measured percentage **truncated** to two decimals.
  `zci coverage` compares hundredths by flooring both sides, so the truncated
  floor passes on the run that produced it.
- A floor only ever moves **up**. Raise it from a fresh measurement on the
  platform that enforces it (linux, as `ubuntu-latest` does in CI); never lower
  it to turn a red run green.
- A new member with no entry fails the gate: not adding a floor is not the same
  as passing one.

## The measured record (2026-12-16)

Measured on linux_x64 with Dart 3.14.0 / Flutter 3.50.1, one
`dart run zuraffa_ci:zci coverage --min 0 --json` per member directory.

| Member | Measured | Floor |
| --- | --- | --- |
| `zuraffa_auth_platform_interface` | 30/77 = 38.96% | 38.96 |
| `zuraffa_auth` | 362/407 = 88.94% | 88.94 |
| `zuraffa_auth_android` | 109/122 = 89.34% | 89.34 |
| `zuraffa_auth_ios` | 128/142 = 90.14% | 90.14 |
| `zuraffa_auth_macos` | 132/146 = 90.41% | 90.41 |
| `zuraffa_auth_firebase` | not measurable by `zci coverage` | exempt |
| `zuraffa_auth/example` | not measured (demo app) | exempt |

## Why the Flutter member is exempt

`zci coverage` runs the suite with `dart test`. `zuraffa_auth_firebase` is a
Flutter member whose tests load `package:flutter` (through `firebase_auth`), and
`dart test` cannot provide `dart:ui`:

```
Failed to load "test/firebase_auth_channel_test.dart":
/home/arrrrny/flutter/packages/flutter/lib/foundation.dart:12:1: Error: Dart
library 'dart:ui' is not available on this platform.
```

The fleet keeps ONE coverage implementation (`zci coverage`) rather than a
second per-repo engine, so the member is exempt by name instead of measured by
a bespoke lcov reader. Its suite still runs in the workspace `Test` step
(`zci workspace test` runs `flutter test` for Flutter members), so the member
is tested, just not coverage-gated. Lift the exemption when `zci coverage`
gains a Flutter test runner.

## Why the example app is exempt

`packages/zuraffa_auth/example` is a `publish_to: none` Flutter demo, not a
fleet member: `test.yml` excludes it from member CI (`pub get --no-example`,
`analyze lib test`). It is still a workspace member (the root `workspace:` list
includes it), so the gate accounts for it with an `exempt` line rather than
leaving it silently ungated. Its widget test cannot run under `dart test`
either (Flutter), so `zci coverage` could not measure it.
