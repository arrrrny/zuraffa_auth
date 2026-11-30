When you first `git clone` this repository onto a clean machine, the packages will not resolve until you run **one** setup command: `./scripts/strip_fleet_overrides.sh`. This page explains *why* that step exists, *what* it removes, *what* it deliberately keeps, and *how* the repository guarantees it stays correct. It is the environment-setup prerequisite for everything else in the Get Started track — read it before you attempt a build, a test run, or a publish dry-run.

Sources: [README.md](README.md#L59-L80), [PUBLISH.md](PUBLISH.md#L32-L54)

## Why a Fresh Clone Needs a Setup Step

This repository is one member of a larger **fleet** of Zuraffa packages that live in sibling checkouts on the maintainer's machine. To develop against unreleased sibling code, each member's `pubspec.yaml` carries a `dependency_overrides` block that redirects the two family dependencies — `zuraffa` and `zuraffa_session` — to paths **outside** this repository, at `../../../zuraffa` and `../../../zuraffa_session`. Those targets resolve only where the checkouts sit side by side; on a fresh clone or a CI runner the paths simply do not exist, so `pub get` fails before any code compiles.

The situation is made trickier by the fact that a committed edit is **not durable**: the fleet tooling (`../zuraffa/scripts/update_fleet.sh`) regenerates those override blocks on every fleet bump, so the stanzas reappear regardless of what you commit here. The repository's answer is therefore not "delete the stanzas" but "strip them at setup time, on any machine that lacks the siblings."

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L27), [PUBLISH.md](PUBLISH.md#L34-L41)

The diagram below contrasts the two worlds. On the maintainer machine the override paths point at real sibling checkouts; on a fresh clone the same paths point at nothing, which is exactly the gap the strip closes.

```mermaid
flowchart TB
    subgraph Maintainer["Maintainer machine — siblings side by side"]
        direction LR
        A1["zuraffa_auth/pubspec.yaml"] -->|"zuraffa: ../../../zuraffa"| S1["../../../zuraffa ✓ exists"]
        A1 -->|"zuraffa_session: ../../../zuraffa_session"| S2["../../../zuraffa_session ✓ exists"]
    end
    subgraph Clone["Fresh clone / CI runner — repo only"]
        direction LR
        B1["zuraffa_auth/pubspec.yaml"] -->|"same override paths"| M["../../../zuraffa ✗ missing"]
        B1 -->|"same override paths"| M2["../../../zuraffa_session ✗ missing"]
    end
    Clone -.->|"strip_fleet_overrides.sh removes the two stanzas"| Fixed["pub get / analyze / test succeed"]
```

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L5-L16), [.github/workflows/test.yml](.github/workflows/test.yml#L61-L70)

## What `dependency_overrides` Are (and Which Ones Matter)

A `dependency_overrides` block in a `pubspec.yaml` forces a dependency to resolve from a specific source, overriding whatever the normal version constraint would pick. This repository uses two *kinds* of override, and the strip is surgical about the difference. **Out-of-repo** overrides climb at least three directory levels (`../../../…`) to reach sibling checkouts — these are the dev-only stanzas that must be removed. **In-repo** overrides climb exactly one level (`../zuraffa_auth`, `../zuraffa_auth_platform`) to reach another member of *this* repository — these are legitimate and must be preserved. A third entry, the fleet-wide `xml: 7.1.0` pin, is a plain version override that must also survive.

| Override entry | Path shape | Lives where | Strip behavior |
| --- | --- | --- | --- |
| `zuraffa` | `../../../zuraffa` (≥3 levels up) | Maintainer machine only | **Removed** |
| `zuraffa_session` | `../../../zuraffa_session` (≥3 levels up) | Maintainer machine only | **Removed** |
| `zuraffa_auth` (in-repo) | `../zuraffa_auth` (1 level up) | Dev wiring between members | **Kept** |
| `zuraffa_auth_platform` (in-repo) | `../zuraffa_auth_platform` (1 level up) | Dev wiring between members | **Kept** |
| `xml` | `7.1.0` (version, not path) | Fleet-wide policy | **Kept** |

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L20-L25), [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L46-L52)

The committed `pubspec.yaml` files in this checkout currently show **only** the `xml: 7.1.0` pin — the two out-of-repo stanzas are absent from the committed tree because they are regenerated locally by fleet tooling rather than committed. That means on a fresh clone the strip is effectively a safe no-op, but it remains the *blessed* step precisely because the maintainer's working tree (and any machine that ran the fleet tool) will carry the stanzas that need removing.

Sources: [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L37-L40), [packages/zuraffa_auth_platform/pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L20-L21)

## The Strip, Step by Step

Run the strip once from the repository root, before any `pub get`, `analyze`, `test`, or `publish --dry-run`. The script walks every member `pubspec.yaml` and every `example/pubspec.yaml`, removes only the two out-of-repo stanzas via a targeted regular expression, and then re-scans each file to fail loudly if any `../../../` path survived.

```bash
./scripts/strip_fleet_overrides.sh
# pure-Dart members resolve with the dart toolchain:
for d in packages/zuraffa_auth packages/zuraffa_auth_platform \
         packages/zuraffa_auth_android packages/zuraffa_auth_ios \
         packages/zuraffa_auth_macos; do (cd "$d" && dart pub get --no-example); done
# the Flutter member and the example app need the Flutter SDK:
(cd packages/zuraffa_auth_firebase && flutter pub get)
(cd packages/zuraffa_auth/example && flutter pub get)
```

Sources: [README.md](README.md#L59-L76)

The flowchart below is the exact sequence a beginner should follow, from clone to a green local resolution.

```mermaid
flowchart TD
    A["git clone the repo"] --> B["cd into the repo root"]
    B --> C["./scripts/strip_fleet_overrides.sh"]
    C --> D["Scans every packages/*/pubspec.yaml + example/pubspec.yaml"]
    D --> E["Removes zuraffa + zuraffa_session stanzas (≥3 levels up)"]
    E --> F["Keeps in-repo overrides + xml pin"]
    F --> G{"Any ../../../ left?"}
    G -->|"yes"| H["exit 1 — FAIL, inspect the pubspec"]
    G -->|"no"| I["Pure-Dart members: dart pub get --no-example"]
    G -->|"no"| J["Flutter member + example: flutter pub get"]
    I --> K["analyze / test / publish --dry-run"]
    J --> K
```

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L36-L62), [.github/workflows/test.yml](.github/workflows/test.yml#L72-L81)

The matching logic is deliberately narrow. For each of the two names it applies the pattern `\n(?:\n)?  <name>:\n    path: (?:\.\./){3,}<name>\n` — a two-line stanza (header plus out-of-repo path), optionally preceded by the blank separator line, where the path climbs **at least three** levels. Anything climbing fewer levels (the one-level in-repo overrides) is left untouched, and the fleet `xml` pin is not a path at all so it is never matched.

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L44-L54)

## Before and After: What the Strip Changes

The table and code pair below show the transformation on a member `pubspec.yaml` as it appears on the maintainer machine versus after the strip. The right-hand column is byte-for-byte the shape of the committed files in this checkout.

| Aspect | Before strip (maintainer machine) | After strip (fresh clone / CI) |
| --- | --- | --- |
| `zuraffa` stanza | `path: ../../../zuraffa` | removed |
| `zuraffa_session` stanza | `path: ../../../zuraffa_session` | removed |
| In-repo overrides | `path: ../zuraffa_auth`, `path: ../zuraffa_auth_platform` | kept |
| `xml` pin | `xml: 7.1.0` | kept |
| `pub get` outcome | fails — sibling path missing | succeeds |

**Before** (maintainer machine, regenerated by fleet tooling):
```yaml
dependency_overrides:
  zuraffa:
    path: ../../../zuraffa
  zuraffa_session:
    path: ../../../zuraffa_session
  xml: 7.1.0
```

**After** (fresh clone / CI — matches the committed tree):
```yaml
dependency_overrides:
  xml: 7.1.0
```

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L5-L25), [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L37-L40)

## The Fleet Pubspecs the Strip Walks

The script does not hard-code a package list; it globs `packages/*/pubspec.yaml` and `packages/*/example/pubspec.yaml`, so every current and future member is covered automatically. Today that is six members plus the example app. The example is a `publish_to: none` Flutter demo and is not a fleet member, but it carries the same override shape and is included in the walk so it resolves after the strip too.

| Pubspec | Toolchain | Role |
| --- | --- | --- |
| `packages/zuraffa_auth/pubspec.yaml` | Dart | Pure-Dart port + service |
| `packages/zuraffa_auth_platform/pubspec.yaml` | Dart | Shared channel envelope core |
| `packages/zuraffa_auth_android/pubspec.yaml` | Dart | Android adapter |
| `packages/zuraffa_auth_ios/pubspec.yaml` | Dart | iOS adapter |
| `packages/zuraffa_auth_macos/pubspec.yaml` | Dart | macOS adapter |
| `packages/zuraffa_auth_firebase/pubspec.yaml` | Flutter | Firebase provider (plugin plumbing) |
| `packages/zuraffa_auth/example/pubspec.yaml` | Flutter | Runnable demo (`publish_to: none`) |

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L36-L38), [.github/workflows/test.yml](.github/workflows/test.yml#L34-L49), [packages/zuraffa_auth/example/pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L1-L15)

## How the Repository Enforces the Strip

The strip is not a suggestion buried in a README — it is wired into two independent enforcement points. First, **CI runs it before every member job**: `.github/workflows/test.yml` executes `bash "$GITHUB_WORKSPACE/scripts/strip_fleet_overrides.sh" "$GITHUB_WORKSPACE"` as an explicit step, then proceeds to `pub get`, `analyze`, `test`, and the publish dry-run. Second, a **fresh-clone hygiene test** in `zuraffa_auth_platform` pins the script's behavior so it cannot silently regress.

Sources: [.github/workflows/test.yml](.github/workflows/test.yml#L69-L81), [PUBLISH.md](PUBLISH.md#L47-L54)

The hygiene test is clever about *what* it tests. Because the maintainer's working tree legitimately carries the sibling stanzas, the test does not assert against the live tree — it copies the strip script and every fleet pubspec into a **temp directory shaped like the repo**, runs the strip there, and asserts three properties: the fleet walk covers every member plus the example; after the strip every remaining override path resolves *inside* the temp root and exists on disk; and the strip drops only the `zuraffa`/`zuraffa_session` keys while remaining **idempotent** (a second pass produces identical bytes).

Sources: [packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L5-L24), [packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L88-L114)

```mermaid
flowchart LR
    T["Temp copy of repo<br/>(script + all fleet pubspecs)"] --> R1["Run strip (pass 1)"]
    R1 --> C1["Assert: every override path<br/>resolves inside temp root & exists"]
    C1 --> C2["Assert: only zuraffa /<br/>zuraffa_session keys dropped"]
    C2 --> R2["Run strip (pass 2)"]
    R2 --> C3["Assert: bytes identical<br/>(idempotent)"]
```

Sources: [packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L135-L214)

## `restore_dev_setup.sh` Is a Deliberate No-Op

You may notice a sibling script, `scripts/restore_dev_setup.sh`, and wonder whether you must run it to "undo" the strip. You do not. It exists only to satisfy a shared release-tooling convention and prints that there is nothing to restore: overrides are never committed, and `pub` drops whatever overrides remain from the published graph anyway. In other words, the strip is a one-directional setup step with no reverse operation to perform.

Sources: [scripts/restore_dev_setup.sh](scripts/restore_dev_setup.sh#L1-L7), [PUBLISH.md](PUBLISH.md#L22-L22)

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `strip_fleet_overrides.sh: no packages/ under '<root>'` (exit 2) | Ran with a wrong repo-root argument | Run from the repo root, or pass the correct root as the first argument |
| `strip_fleet_overrides.sh: FAIL — … still carries an out-of-repo path` (exit 1) | A stanza survived the regex (unexpected formatting) | Open the named pubspec; the stanza must be exactly a two-line header + `path:` entry |
| `pub get` still fails resolving `zuraffa` | Strip not run, or run against a different root | Re-run `./scripts/strip_fleet_overrides.sh` from the repo root |
| Example app will not resolve | Needs the Flutter SDK, not just Dart | `cd packages/zuraffa_auth/example && flutter pub get` |
| Unsure if the strip is safe to repeat | — | It is idempotent; running it repeatedly is a no-op once the stanzas are gone |

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L27-L34), [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L55-L62), [README.md](README.md#L67-L80)

## Verifying Success and Next Steps

A successful setup ends with the strip printing a summary line naming how many pubspecs it scanned, and each member resolving under `dart pub get` (or `flutter pub get` for the Flutter member and the example). From there, the natural progression is to run the full gate locally, then to open the runnable example. To reproduce the exact CI gate on your own machine — including the strip step — see [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh). To see the framework in action once resolution succeeds, continue to [The Runnable Example App: Sign-In, Restore, Refresh, Sign-Out](5-the-runnable-example-app-sign-in-restore-refresh-sign-out). If you came here from the install guide and want to understand the family layout the overrides refer to, read [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix). The release-side counterpart of this setup (how the same overrides are handled at publish time) is covered in [Mono-Version Release Pipeline: Version Gates, Changelog Propagation, Publish Order](28-mono-version-release-pipeline-version-gates-changelog-propagation-publish-order).