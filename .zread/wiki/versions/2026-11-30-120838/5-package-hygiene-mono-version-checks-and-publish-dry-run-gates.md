A federated Dart monorepo publishes six packages as one product, and every one of those packages can be broken in a way that no unit test sees: a `dependency_overrides` path that only exists on the maintainer's laptop, a version number that drifted between members, or a pubspec that `pub.dev` will reject at upload time. This page documents the three automated gates that catch exactly those failures — **package hygiene** (the blessed override strip plus the pubspec-structure tests), the **mono-version check** (one fleet version, enforced as a CI job), and the **publish dry-run gate** (validation errors block, warnings do not) — and shows how to run each one locally before you push.

Sources: [test.yml](.github/workflows/test.yml#L1-L12), [PUBLISH.md](PUBLISH.md#L17-L31)

## The Three Gates and Where They Live

The gates are layered so that each one answers a different question, and each one runs at the earliest moment it can be answered: hygiene at `pub get` time on any machine, mono-version on every push and pull request, and the dry-run both in CI and again inside the release script itself.

```mermaid
flowchart TD
    A[Developer machine / fresh clone] --> B[strip_fleet_overrides.sh]
    B --> C[pub get / analyze / test]
    C --> D{Hygiene tests in<br/>platform + android/ios/macos}
    A --> E[git push / pull_request]
    E --> F[CI job: fleet-version-consistency<br/>check_fleet_versions.sh]
    E --> G[CI matrix: analyze + test +<br/>publish --dry-run per member]
    F --> H{Gate green?}
    G --> H
    H -->|yes| I[prepare_for_publish.sh<br/>bump + CHANGELOG + branch]
    I --> J[publish.sh<br/>dry-run gate + publish + wait]
    D -->|fail| Z[Blocked before review]
    H -->|fail| Z
    J -->|validation errors| Z
```

The mono-version job is deliberately a separate job rather than a matrix entry, so a version mismatch is named by its own check instead of being buried in one member's test log. The dry-run, by contrast, is a matrix step, because validation is per-package and a failure must name the offending member.

Sources: [test.yml](.github/workflows/test.yml#L22-L52), [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L1-L23), [publish.sh](scripts/publish.sh#L1-L12)

## Package Hygiene: The Out-of-Repo Override Problem

Every member pubspec carries a `dependency_overrides` block, and most of its entries are legitimate and permanent: the fleet-wide `xml: 7.1.0` pin exists so graphs that still transitively pull the abandoned `minio` (xml 6.x) resolve cleanly, and the in-repo dev overrides (`path: ../zuraffa_auth`, `path: ../zuraffa_auth_platform`) resolve inside this repository. The problem is the two stanzas that point **outside** the repo — `zuraffa: path: ../../../zuraffa` and `zuraffa_session: path: ../../../zuraffa_session` — whose targets exist only where the fleet checkouts sit side by side on the maintainer machine. Worse, the fleet tooling (`../zuraffa/scripts/update_fleet.sh`) regenerates those blocks on every fleet bump, so deleting them by hand in a committed pubspec is not a durable fix: the next bump puts them back.

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L37-L40), [PUBLISH.md](PUBLISH.md#L32-L45), [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L27)

### The Blessed Strip

`scripts/strip_fleet_overrides.sh` is the single blessed setup step for any machine without the sibling checkouts. It is a Python-in-bash regex pass over every `packages/*/pubspec.yaml` **and** every `packages/*/example/pubspec.yaml`, removing only stanzas whose path climbs at least three levels (`(?:\.\./){3,}`) — which is precisely the discriminator between an out-of-repo sibling and an in-repo dev override one level up. After rewriting each file it re-greps for `../../../` and exits 1 if any survived, so a partially-applied strip fails loudly instead of leaving a pubspec that resolves only on one laptop. The whole pass is idempotent: a second run is a no-op, which is what makes it safe to put in CI before every job.

Sources: [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L28-L62)

| Pubspec entry | Path shape | Survives the strip? | Why |
| --- | --- | --- | --- |
| `zuraffa` / `zuraffa_session` | `../../../<name>` | **No** — removed | Targets exist only beside the fleet checkouts (#22) |
| `zuraffa_auth`, `zuraffa_auth_platform` | `../<member>` | Yes | In-repo dev overrides, pinned by hygiene tests |
| `xml: 7.1.0` | version pin | Yes | Fleet-wide resolution policy for legacy `minio` graphs |
| Example app `dependency_overrides` | mixed | Only out-of-repo stanzas removed | Example is `publish_to: 'none'`, never published |

Sources: [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L44-L58), [example/pubspec.yaml](packages/zuraffa_auth/example/pubspec.yaml#L27-L31)

### Hygiene as Executable Tests

The strip is not merely documented — it is pinned by tests, and the pinning strategy is subtle. `packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart` deliberately does **not** assert against the working tree, because on the maintainer checkout the fleet tooling legitimately re-adds the sibling stanzas. Instead it copies the strip script and every fleet pubspec into a temp tree shaped like the repo, runs the strip there, and asserts three properties: every remaining `dependency_overrides` path resolves inside the temp root and exists on disk; only the `zuraffa`/`zuraffa_session` keys were dropped (the in-repo overrides and the `xml` pin are compared key-by-key against the pre-strip set); and a second strip leaves every file byte-identical.

Sources: [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L1-L24), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L85-L114), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L135-L214)

The three platform adapters each carry a second, complementary hygiene group that asserts the **publish graph structurally** rather than against literal version strings: the adapter must contain `path: ../zuraffa_auth`, its `zuraffa_auth` and `zuraffa_auth_platform` constraints must equal `^<version>` read from the app and platform pubspecs respectively, and its `zuraffa` / `zuraffa_session` constraints must ride along with the app package's own. Because the expectations are derived from the sibling files at test time, an intentional fleet bump rewrites all the pubspecs together and the test stays green — it only fails when the family drifts apart.

Sources: [android_auth_adapter_test.dart](packages/zuraffa_auth_android/test/android_auth_adapter_test.dart#L540-L574), [ios_auth_adapter_test.dart](packages/zuraffa_auth_ios/test/ios_auth_adapter_test.dart#L562-L596), [macos_auth_adapter_test.dart](packages/zuraffa_auth_macos/test/macos_auth_adapter_test.dart#L577-L597)

| Package | Fresh-clone strip test | Publish-graph hygiene test |
| --- | --- | --- |
| `zuraffa_auth` (app) | — (covered by the platform test's fleet walk) | — |
| `zuraffa_auth_platform` | **Yes** (`fresh_clone_hygiene_test.dart`) | via the strip test's key-preservation assertion |
| `zuraffa_auth_android` | — | **Yes** |
| `zuraffa_auth_ios` | — | **Yes** |
| `zuraffa_auth_macos` | — | **Yes** |
| `zuraffa_auth_firebase` | — | — (its suite is `firebase_auth_channel_test.dart`) |

Sources: [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L47-L62), [test.yml](.github/workflows/test.yml#L31-L46)

## The Mono-Version Gate

The fleet policy is one sentence with teeth: every member publishes at one version, every `zuraffa` constraint rides at `^<version>`, and the README install guide names the same version. `scripts/check_fleet_versions.sh` turns that sentence into four assertions and exits non-zero on any violation, with a distinct message per failure so the fix is obvious from the log alone. It reads `zuraffa_auth`'s version as the fleet reference, then loops the six members.

Sources: [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L33), [PUBLISH.md](PUBLISH.md#L64-L65)

| Assertion | Failure message | Typical cause |
| --- | --- | --- |
| member `version:` == fleet version | `FAIL: <member> is X, fleet version is Y` | A member was bumped alone |
| member `zuraffa:` constraint == `^<fleet>` | `FAIL: <member> constrains zuraffa as X, expected ^Y` | Fleet tooling not re-run after a bump |
| README contains `zuraffa_auth: ^<fleet>` | `FAIL: README install guide does not mention Y` | Install guide left at the previous release |
| all of the above | `OK: all members and the zuraffa constraint agree at …` | — |

Sources: [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L19-L43)

This gate is not decorative, and the current checkout proves it: all six pubspecs sit at `7.6.1` and every `zuraffa` constraint reads `^7.6.1`, but the README install guide still shows `zuraffa_auth: ^7.3.2` under a heading that says "fleet 7.3.0" — so running the script here exits `1` with the README failure. That is the gate doing its job: the mono bump landed in the pubspecs and the docs half of the same change did not, which is exactly the drift the policy exists to prevent.

Sources: [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L6-L16), [README.md](README.md#L35-L52), [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L35-L38)

In CI the script is the entire body of the `fleet-version-consistency` job — checkout, then run — so a mismatch blocks the run before any Dart tooling is installed. The release-side counterpart is `prepare_for_publish.sh`, which performs the same alignment in bulk: it requires a clean tree and a semver argument, creates `publish-<version>`, rewrites `version:` in all six pubspecs, and rewrites each in-family `zuraffa_auth: ^…` constraint to `^<version>`. Note the division of labour — the script aligns the `zuraffa_auth` constraints, while the `zuraffa` / `zuraffa_session` constraints are owned by the fleet tooling, which is why the CI check reads them but the prep script does not write them.

Sources: [test.yml](.github/workflows/test.yml#L22-L29), [prepare_for_publish.sh](scripts/prepare_for_publish.sh#L7-L31)

## The Publish Dry-Run Gate: Errors Block, Warnings Do Not

`dart pub publish --dry-run` exits `65` for warnings-only runs *and* for validation errors, so the exit code alone cannot gate a release. Both gates therefore parse the output text, and both deliberately let warnings through — the most common warning is a stale per-package CHANGELOG, and the strip step itself dirties the pubspec, which adds a benign "checked-in file is modified" warning. Only validation **errors** abort.

Sources: [test.yml](.github/workflows/test.yml#L102-L126), [publish.sh](scripts/publish.sh#L20-L29)

```mermaid
flowchart LR
    A[dart pub publish --dry-run] --> B{exit code}
    B -->|0| C[Pass]
    B -->|65| D{output matches<br/>error regex?}
    B -->|other| E[FAIL: could not run<br/>network / proxy / TLS]
    D -->|yes| F[FAIL: validation errors]
    D -->|no| C
```

The CI step adds one refinement the release script does not need: any non-zero exit that is not `65` means the dry-run could not complete at all, and that is a hard failure with a `::error::` annotation naming the matrix member — never a silent pass. The error regex is version-aware, matching both the current 3.13.x phrasing (`found the following N errors:`) and the legacy `Package has N error.` summary, while the warnings phrasing (`following N potential issues:`) matches neither.

Sources: [test.yml](.github/workflows/test.yml#L107-L125)

| Aspect | CI matrix step | `scripts/publish.sh` |
| --- | --- | --- |
| Scope | one member per job, named by the matrix | all six, in dependency order |
| Already published | not checked | skipped via the pub.dev API (`nothing to do`) |
| Output shown | `tail -10` | `tail -4` |
| Non-65 non-zero exit | hard fail with `::error::` | not distinguished (`|| true`, then regex) |
| Error detection | `found the following N errors:` or `Package has N error` | `Package has N error` or `N errors?` at line end |
| After success | job ends | `dart pub publish --force`, then poll pub.dev up to 30 × 10 s before dependents publish |

Sources: [test.yml](.github/workflows/test.yml#L107-L125), [publish.sh](scripts/publish.sh#L12-L36)

The publish order matters because the adapters declare the app package and platform core as hosted dependencies: `zuraffa_auth` → `zuraffa_auth_platform` → `android` → `ios` → `macos` → `firebase`. One documentation caveat worth knowing: `PUBLISH.md`'s package list was generated before the Firebase member existed and names only five packages, while both `publish.sh` and `check_fleet_versions.sh` carry all six — trust the scripts for order and membership.

Sources: [publish.sh](scripts/publish.sh#L3-L10), [PUBLISH.md](PUBLISH.md#L5-L15), [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L9-L9)

## Running the Gates Before You Push

The full local reproduction of the CI gate — including the strip step, the matrix expansion, and the dry-run step — is covered in [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh). For the two gates on this page, the direct commands are:

```bash
./scripts/check_fleet_versions.sh          # mono-version gate (README included)
./scripts/strip_fleet_overrides.sh         # hygiene setup; idempotent
dart pub get --no-example                  # then analyze / test per member
dart pub publish --dry-run                 # per member; errors block, warnings do not
```

| Symptom | Gate that fired | Fix |
| --- | --- | --- |
| `FAIL: <member> is X, fleet version is Y` | mono-version | Re-run the fleet bump so all six pubspecs move together |
| `FAIL: README install guide does not mention Y` | mono-version | Update the install snippet and heading in `README.md` in the same change |
| `strip…FAIL — still carries an out-of-repo path` | hygiene | A stanza shape changed; inspect the pubspec rather than re-running blindly |
| `override path "…" resolves outside the repo` | hygiene test | Run the strip on a fresh clone; never commit a hand-edited override block |
| `publish dry-run could not run (exit N)` | dry-run | Network/proxy/TLS problem, not a package problem — fix the environment |
| `publish dry-run found validation errors` | dry-run | Fix the pubspec/metadata; warnings such as a stale CHANGELOG are expected |

Sources: [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L22-L38), [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L55-L58), [fresh_clone_hygiene_test.dart](packages/zuraffa_auth_platform/test/fresh_clone_hygiene_test.dart#L145-L165), [test.yml](.github/workflows/test.yml#L112-L125)

## Where to Go Next

The release mechanics that consume these gates — the mono-version bump, CHANGELOG propagation into every member, and the publish order with its propagation waits — are the subject of [Release Pipeline: Mono-Version Bump, CHANGELOG Propagation, and Publish Order](26-release-pipeline-mono-version-bump-changelog-propagation-and-publish-order). For the offline CI runner that executes the very workflow steps described here, see [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh), and for the conventions that decide where a fix belongs (package-level versus fleet-level), see [Repository Conventions: Misfire Rule, Package-Level Fixes, and PR Pool](27-repository-conventions-misfire-rule-package-level-fixes-and-pr-pool).