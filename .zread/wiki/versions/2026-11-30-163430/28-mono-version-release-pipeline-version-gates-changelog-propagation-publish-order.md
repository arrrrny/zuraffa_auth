The `zuraffa_auth` repository is not six independently versioned packages — it is **one release unit wearing six pubspecs**. Every member of the federated family (`zuraffa_auth`, `zuraffa_auth_platform`, and the four adapters) carries an identical version number, moves its in-family constraints in lockstep, and ships to pub.dev in a fixed dependency-respecting order. This page documents the machinery that makes that guarantee enforceable rather than aspirational: the **version gate** that fails CI on drift, the **changelog propagation** that fans a single root entry into every package, and the **publish order** that respects the dependency topology while waiting on pub.dev propagation between steps.

Sources: [PUBLISH.md](PUBLISH.md#L1-L31), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L9)

## The Mono-Version Contract

The policy is stated in one sentence at the foot of the publish configuration: *every package in the zuraffa fleet shares one version number*, and whenever a version is updated the README install guide **must** be updated to that release version in the same change. This is the contract that the rest of the pipeline exists to enforce. The repository's own history shows the discipline in action — the most recent commits are a series of `chore(fleet): mono-version alignment to 7.6.1` / `7.6.0` / `7.5.0` bumps, each touching the whole family at once rather than a single member.

Sources: [PUBLISH.md](PUBLISH.md#L62-L65), [README.md](README.md#L36-L41)

The contract has three observable surfaces that must agree at any instant: the `version:` field of every member pubspec, the `zuraffa:` constraint each member declares, and the install snippet in the root README. The next three sections take each surface in turn — first the gate that checks them, then the changelog that records them, then the order in which they are published.

## Version Gates: The Policy Made Executable

The mono-version rule is explicitly *a gate, not prose* (spec 1205 FR-11). `scripts/check_fleet_versions.sh` reads the fleet version from `zuraffa_auth`'s pubspec as the source of truth, then asserts three invariants across all six members and the README. It is wired as the first job in the CI matrix, so a drift fails the build before any package is analyzed or tested.

| Gate | Assertion | Failure message |
|------|-----------|-----------------|
| **Version parity** | every member's `version:` equals the fleet version | `FAIL: <member> is <v>, fleet version is <fleet>` |
| **Constraint alignment** | every member's `zuraffa:` constraint equals `^<fleet>` | `FAIL: <member> constrains zuraffa as <c>, expected ^<fleet>` |
| **README install guide** | root `README.md` contains `zuraffa_auth: ^<fleet>` | `FAIL: README install guide does not mention <fleet>` |

Sources: [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L11-L43), [.github/workflows/test.yml](.github/workflows/test.yml#L22-L29)

A precise, verifiable observation about the current tree: all six pubspecs sit at `7.6.1`, but the README install snippet still pins `zuraffa_auth: ^7.3.2` under an `## Install (fleet 7.3.0)` heading. Because the gate greps the README for `^7.6.1`, **the README clause of the version gate is currently red** — the exact failure mode the "same change" rule in the contract exists to prevent. This is not speculation; it is the direct result of the fleet bump landing without the install guide riding along.

Sources: [README.md](README.md#L36-L53), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L35-L38)

```mermaid
flowchart TD
    A["check_fleet_versions.sh"] --> B["fleet = version_of(zuraffa_auth)"]
    B --> C{"every member<br/>version == fleet?"}
    C -- no --> F["FAIL + exit 1"]
    C -- yes --> D{"every member<br/>zuraffa == ^fleet?"}
    D -- no --> F
    D -- yes --> E{"README contains<br/>zuraffa_auth: ^fleet?"}
    E -- no --> F
    E -- yes --> G["OK + exit 0"]
    F --> H["CI job: fleet-version-consistency"]
    G --> H
```

## Changelog Propagation: One Entry, Six Files

Release notes are authored **once**, as a `## <version>` entry at the top of the root `CHANGELOG.md`. `scripts/prepare_for_publish.sh` then propagates that single entry into every package changelog, so a reader on pub.dev sees the same release narrative regardless of which member they land on. The extraction is a small `awk` program that prints from the matching `## <version>` header up to (but not including) the next `##` header — a bounded slice, not the whole file.

Sources: [PUBLISH.md](PUBLISH.md#L24-L30), [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L33-L48)

Propagation has a deliberate fallback and an idempotency guard. If the root changelog carries no entry for the version, the script synthesizes a minimal one from the last commit subject (`## <version>` + `- <subject>`), so a release is never blocked by a missing note. Before prepending, it greps each package changelog for `^## <version>` and skips any file that already has it — re-running the prep script is therefore safe and does not duplicate entries.

| Step | Mechanism | Guard / fallback |
|------|-----------|------------------|
| Extract | `awk` slices `## <version>` → next `##` | — |
| Fallback | last commit subject as the entry | used only when extraction is empty |
| Propagate | `printf entry | cat - changelog` prepend | `grep -q "^## <version>"` skips existing |
| Commit | `git commit -m "Prepare for publishing version <v>"` | on `publish-<version>` branch |

Sources: [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L36-L52)

The result is visible in the committed tree: `packages/zuraffa_auth/CHANGELOG.md` and `packages/zuraffa_auth_platform/CHANGELOG.md` both open with the identical `## 7.6.1 - 2026-11-20` entry, while the root `CHANGELOG.md` carries the fuller fleet narrative plus an `## Unreleased` section that accumulates between releases.

Sources: [packages/zuraffa_auth/CHANGELOG.md](packages/zuraffa_auth/CHANGELOG.md#L1-L4), [packages/zuraffa_auth_platform/CHANGELOG.md](packages/zuraffa_auth_platform/CHANGELOG.md#L1-L4), [CHANGELOG.md](CHANGELOG.md#L1-L34)

## Publish Order: Dependency Topology as a Fixed Sequence

Publish order is not alphabetical or arbitrary — it is a **topological sort of the dependency graph**, with the app-facing package first. The adapters declare `zuraffa_auth` and `zuraffa_auth_platform` as hosted dependencies, so those two must already exist on pub.dev at the target version before any adapter can resolve. `publish.sh` hard-codes the resulting order, and `PUBLISH.md` documents the same sequence.

```mermaid
flowchart LR
    A["zuraffa_auth<br/>(app package)"] --> P["zuraffa_auth_platform<br/>(channel core)"]
    P --> AND["zuraffa_auth_android"]
    P --> IOS["zuraffa_auth_ios"]
    P --> MAC["zuraffa_auth_macos"]
    A --> FB["zuraffa_auth_firebase"]
    P --> FB
    AND -.-> SEQ["publish order:<br/>auth → platform → android → ios → macos → firebase"]
    IOS -.-> SEQ
    MAC -.-> SEQ
    FB -.-> SEQ
```

| # | Package | Role | Depends on (in-family) |
|---|---------|------|------------------------|
| 1 | `zuraffa_auth` | app-facing port + service | — |
| 2 | `zuraffa_auth_platform` | shared channel envelope | `zuraffa_auth` |
| 3 | `zuraffa_auth_android` | Android adapter | `zuraffa_auth`, `zuraffa_auth_platform` |
| 4 | `zuraffa_auth_ios` | iOS adapter | `zuraffa_auth`, `zuraffa_auth_platform` |
| 5 | `zuraffa_auth_macos` | macOS adapter | `zuraffa_auth`, `zuraffa_auth_platform` |
| 6 | `zuraffa_auth_firebase` | Firebase provider (Flutter) | `zuraffa_auth`, `zuraffa_auth_platform` |

Sources: [scripts/publish.sh](scripts/publish.sh#L1-L14), [packages/zuraffa_auth_android/pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L10-L14), [packages/zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L10-L20)

Two policies make the loop robust. First, **idempotency**: before publishing, the script queries `https://pub.dev/api/packages/<pkg>` and skips any package whose target version is already present, so a re-run resumes rather than double-publishes. Second, **propagation wait**: after each successful publish it polls the pub.dev API up to 30 times at 10-second intervals (a 5-minute ceiling) so dependents never resolve against a version that has not yet propagated.

Sources: [scripts/publish.sh](scripts/publish.sh#L16-L36)

The dry-run gate is deliberately narrow. `dart pub publish --dry-run` exits non-zero on warnings as well as errors, so the script captures output and blocks **only** on validation errors (`Package has N error` / `found the following N errors`) — a stale per-package changelog is the most common warning and must not abort a release (issue #19). The CI workflow mirrors this exact policy: it treats exit code 65 (warnings-only) as a pass, any other non-zero exit as "could not run" and fails, and greps the same error patterns to gate.

Sources: [scripts/publish.sh](scripts/publish.sh#L20-L29), [.github/workflows/test.yml](.github/workflows/test.yml#L102-L126)

## Branch, Tag, and Merge: Closing the Release

The publish branch created by the prep script (`publish-<version>`) is the unit that `push_to_master.sh` closes out. It locates the branch, derives the version from its name, refuses to merge a branch with no commits beyond master, then performs a `--no-ff` merge into master, tags the merge with the bare version, and pushes master with tags. With `-f` it also deletes the local and remote publish branch, leaving master and the tag as the only durable record.

Sources: [scripts/push_to_master.sh](scripts/push_to_master.sh#L1-L23), [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L17-L23)

```mermaid
flowchart TD
    A["write ## <v> in root CHANGELOG.md"] --> B["prepare_for_publish.sh <v><br/>branch + bump + propagate + commit"]
    B --> C["git push origin publish-<v>"]
    C --> D["publish.sh<br/>dry-run → publish → wait, in order"]
    D --> E["push_to_master.sh -f<br/>merge --no-ff → tag → push → delete branch"]
    E --> F["master + tag <v>"]
```

## The Dev-Override Strip and the Publish Seam

A subtlety that makes the whole pipeline reproducible on any machine is that **pub ignores `dependency_overrides` when publishing**, so the committed dev overrides never leak into the published graph — `restore_dev_setup.sh` is therefore a documented no-op ("nothing to restore"). What does need handling is the *resolution* environment: the member pubspecs carry out-of-repo `path: ../../../zuraffa` and `../../../zuraffa_session` stanzas that exist only on the maintainer's machine. `strip_fleet_overrides.sh` removes **only** those two stanzas (paths climbing three or more levels), keeps the in-repo `../zuraffa_auth` overrides and the fleet `xml` pin, and is idempotent — the blessed setup step for fresh clones and CI, run before every member job.

Sources: [scripts/restore_dev_setup.sh](scripts/restore_dev_setup.sh#L1-L7), [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L28), [.github/workflows/test.yml](.github/workflows/test.yml#L61-L70)

## Where to Go Next

The release pipeline is the terminal stage of the quality system documented across this wiki. To understand what the gates protect, read [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing) and [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh). For the dependency topology that dictates publish order, see [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix) and [Architecture Overview: Pure-Dart Port, Pluggable Providers, Platform Adapters](8-architecture-overview-pure-dart-port-pluggable-providers-platform-adapters). The conventions that surround a release — the misfire rule, package-level fixes, and the PR pool — are covered in [Repository Conventions: Misfire Rule, Package-Level Fixes, and the PR Pool](29-repository-conventions-misfire-rule-package-level-fixes-and-the-pr-pool).