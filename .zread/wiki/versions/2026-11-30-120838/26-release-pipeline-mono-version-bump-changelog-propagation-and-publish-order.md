This page documents the release machinery of `zuraffa_auth` as a **single-writer, six-package, one-version pipeline**: a fleet mono-version bump is the only legitimate way a version changes, one root CHANGELOG entry is the single source of release notes, and publication proceeds in a dependency-forced order with pub.dev propagation waits between packages. Everything here is derived from the four scripts under `scripts/`, the two CHANGELOG layers, and the CI gate that pins the policy — no step exists in prose without a script or a workflow job behind it.

Sources: [PUBLISH.md](PUBLISH.md#L1-L30), [scripts/publish.sh](scripts/publish.sh#L1-L10)

## The Mono-Version Invariant and Its Enforcement Gate

The governing rule is stated once, at the bottom of `PUBLISH.md`, and enforced everywhere else: **every package in the fleet shares one version number**, the bump originates outside this repository (`../zuraffa/scripts/update_fleet.sh <version>`), and any version change must carry the README install guide along in the same commit. That last clause is not stylistic — it is the third assertion of a machine check. `scripts/check_fleet_versions.sh` derives the fleet version from `packages/zuraffa_auth/pubspec.yaml`, then requires, for each of the six members, that its own `version:` equals that value **and** that its `zuraffa:` constraint is exactly `^<fleet>`; finally it greps `README.md` for the literal string `zuraffa_auth: ^<fleet>`. Any divergence prints a `FAIL:` line naming the member and exits non-zero. The workflow wires this as its own job, `fleet-version-consistency`, so a mono-version violation is reported as a distinct red check rather than buried inside a package's test log. The design intent is captured in the script's own header: the mono version policy is **a gate, not prose**.

Sources: [PUBLISH.md](PUBLISH.md#L56-L65), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L43), [.github/workflows/test.yml](.github/workflows/test.yml#L22-L29)

A verifiable consequence of this coupling is worth internalizing before you touch a version: the gate is currently **red by construction**. The fleet sits at `7.6.1` in every member pubspec, while `README.md` still advertises `zuraffa_auth: ^7.3.2` under an `## Install (fleet 7.3.0)` heading. Because the check greps for `^7.6.1` and the README contains `^7.3.2`, the README assertion fails independently of any package state. This is precisely the failure mode the mono-version policy exists to surface: a bump that landed in the pubspecs without the mandated install-guide update. The remedy is not a script change but a documentation commit that moves the install block to the fleet version.

Sources: [README.md](README.md#L36-L53), [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L6-L16), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L35-L38)

## Pipeline Topology: Four Scripts, One Direction

The pipeline is a linear chain of four executables, each with a single responsibility and a hard precondition on its predecessor. `prepare_for_publish.sh` mutates the tree on a dedicated branch, `publish.sh` pushes artifacts to pub.dev, `push_to_master.sh` folds the branch back and tags, and `restore_dev_setup.sh` exists only to document that no restoration is required. The two remaining scripts are not stages but *environment adapters*: `strip_fleet_overrides.sh` makes a fresh clone resolvable, and `check_fleet_versions.sh` is the standing invariant.

```mermaid
flowchart TD
    A["Fleet bump<br/>update_fleet.sh &lt;version&gt;"] --> B["Root CHANGELOG.md<br/>`## &lt;version&gt;` at TOP"]
    B --> C["prepare_for_publish.sh &lt;version&gt;<br/>branch publish-&lt;version&gt;"]
    C --> C1["Bump 6 pubspec versions<br/>align zuraffa_auth: ^V"]
    C --> C2["Propagate CHANGELOG entry<br/>into 6 package CHANGELOGs"]
    C1 --> D["git commit<br/>Prepare for publishing version V"]
    C2 --> D
    D --> E["push origin publish-&lt;version&gt;"]
    E --> F["publish.sh<br/>dry-run gate + publish + wait"]
    F --> G["push_to_master.sh -f<br/>merge --no-ff, tag, push, delete"]
    G --> H["master + tag &lt;version&gt;"]
    X["strip_fleet_overrides.sh<br/>fresh clone / CI only"] -.-> F
    Y["check_fleet_versions.sh<br/>CI job, every push/PR"] -.-> B
```

Two properties of this topology matter for anyone running it. First, **the branch is the unit of atomicity**: `prepare_for_publish.sh` refuses to start on a dirty tree and creates `publish-<version>` before touching a single pubspec, so the entire mechanical transformation is reviewable as one diff and revertable as one branch deletion. Second, **publish is idempotent by remote state, not by local state**: `publish.sh` queries `https://pub.dev/api/packages/<pkg>` and skips any package whose version is already present, which means a partially completed release can be resumed by re-running the same command without risk of a duplicate upload.

Sources: [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L7-L23), [scripts/publish.sh](scripts/publish.sh#L9-L18), [scripts/push_to_master.sh](scripts/push_to_master.sh#L6-L14), [scripts/restore_dev_setup.sh](scripts/restore_dev_setup.sh#L1-L7)

## Stage One: The Mono-Version Bump Inside `prepare_for_publish.sh`

The prep script accepts an explicit `X.Y.Z` argument or, failing that, reads the current version out of `packages/zuraffa_auth/pubspec.yaml`; a non-semver argument aborts before any mutation. It then loops over a hard-coded six-member list — `zuraffa_auth`, `zuraffa_auth_platform`, `zuraffa_auth_android`, `zuraffa_auth_ios`, `zuraffa_auth_macos`, `zuraffa_auth_firebase` — applying two `sed` rewrites per pubspec: the `version:` line is replaced wholesale, and every line matching `^( *zuraffa_auth: \^)` is rewritten to `zuraffa_auth: ^<version>`. The precision of that second pattern is the subtle part. It anchors on the literal key `zuraffa_auth` followed by a colon, so it **cannot** match `zuraffa_auth_platform:` or `zuraffa:`, which means the platform-core and cross-family constraints are deliberately left to the external fleet tool rather than rewritten here. In the current tree all six members read `7.6.1` with `zuraffa: ^7.6.1`, `zuraffa_session: ^7.6.1`, `zuraffa_auth: ^7.6.1`, and `zuraffa_auth_platform: ^7.6.1` — a state produced by the fleet bump, not by this script alone.

Sources: [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L7-L31), [packages/zuraffa_auth_platform/pubspec.yaml](packages/zuraffa_auth_platform/pubspec.yaml#L6-L21), [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L6-L16)

The script closes with `git add -A`, a single commit titled `Prepare for publishing version <version>`, and a printed next step. Note what it does **not** do: it never runs `pub get`, never resolves a lockfile, and never consults `pub outdated`. That obligation lives in the repository conventions, which require the lockfile dance — delete `pubspec.lock`, re-resolve, then set every caret constraint to what the resolver actually picked — plus a filed chore issue for every upgrade the declared constraints refused. The rationale is that the lockfile is what ships: a pubspec declaring `^7.3.8` beside a resolved `7.4.2` guarantees the next machine resolves something other than what you just released.

Sources: [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L50-L53), [AGENTS.md](AGENTS.md#L239-L279)

## Stage Two: CHANGELOG Propagation and Its Idempotence Trap

Propagation is an `awk` extraction followed by a guarded prepend. The extractor scans the root `CHANGELOG.md`, flips a flag on the first line matching `^## <version>`, and prints until the next `^## ` header — yielding exactly one release entry. Each of the six package CHANGELOGs is then prepended with that entry **unless it already contains a `^## <version>` header**, in which case the package is skipped. If the root has no entry for the version, a minimal fallback is synthesized from the last commit subject so the release is never blocked on notes.

```mermaid
flowchart LR
    R["root CHANGELOG.md<br/>`## 7.6.1` entry"] --> A["awk extract<br/>header → next `## `"]
    A -->|"entry found"| P{"package has<br/>`## 7.6.1`?"}
    A -->|"no entry"| F["fallback:<br/>last commit subject"]
    F --> P
    P -->|"no"| W["prepend entry<br/>+ blank line"]
    P -->|"yes"| S["skip (idempotent)"]
    W --> C["6 package CHANGELOGs"]
```

The observable result of that guard is a **drift pattern that the pipeline cannot self-correct**. Every package CHANGELOG currently opens with the identical two-line entry `## 7.6.1 - 2026-11-20` / `- Fleet alignment to 7.6.1 and pub.dev 160/160 pana compliance.`, while the root's `7.6.1` entry is a different, longer paragraph about pana example/README additions across twelve packages. Because each package already carries a `## 7.6.1` header, a re-run of the prep script would skip all six and the divergence would persist across releases. The practical rule for advanced operators: **treat the root entry as authoritative and reconcile package CHANGELOGs by hand when the fleet tool has already written a version header**, because the script's idempotence is header-scoped, not content-scoped. A secondary precision note — the extractor's version match is a regex, so the dots in `7.6.1` are wildcards; harmless for real semver, but it means the match is prefix-and-wildcard rather than exact.

Sources: [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L33-L48), [CHANGELOG.md](CHANGELOG.md#L1-L4), [packages/zuraffa_auth/CHANGELOG.md](packages/zuraffa_auth/CHANGELOG.md#L1-L5), [packages/zuraffa_auth_macos/CHANGELOG.md](packages/zuraffa_auth_macos/CHANGELOG.md#L1-L5)

The root CHANGELOG's own structure encodes the two release lineages that share this file. Above the `# Changelog` H1 sit fleet-level entries (`7.6.1`, `7.6.0`, `7.5.0`, … plus an `## Unreleased` block describing the fresh-clone strip and the CI hardening); below it sit the auth-specific releases (`1.1.1`, `1.0.1`) with the explicit note that earlier releases live in each package's own CHANGELOG. The awk extractor is indifferent to the H1 boundary — it stops only at the next `## ` — which is why a fleet entry, not an auth entry, is what propagates.

Sources: [CHANGELOG.md](CHANGELOG.md#L1-L34), [CHANGELOG.md](CHANGELOG.md#L49-L67)

## Stage Three: Publish Order and the Propagation Wait

Publication order is a topological constraint, not a preference. The app-facing `zuraffa_auth` goes first because the federated adapters declare it as a **hosted** dependency; the platform core follows; then the three platform adapters; then the Flutter member, `zuraffa_auth_firebase`, last. After each successful `dart pub publish --force`, the script polls the pub.dev API in a `for i in $(seq 1 30)` loop with `sleep 10`, so dependents never resolve against a version the registry has not yet indexed — up to five minutes of tolerance per package, which is why `PUBLISH.md` budgets 10–30 minutes for the whole run.

| # | Package | Layer | Depends on (in-family) | Why this position |
|---|---------|-------|------------------------|-------------------|
| 1 | `zuraffa_auth` | App / port | — | Adapters declare it hosted; must exist first |
| 2 | `zuraffa_auth_platform` | Shared core | `zuraffa_auth` | Envelope + typed-error plumbing consumed by adapters |
| 3 | `zuraffa_auth_android` | Adapter | `zuraffa_auth`, `_platform` | Resolves against 1 and 2 |
| 4 | `zuraffa_auth_ios` | Adapter | `zuraffa_auth`, `_platform` | Resolves against 1 and 2 |
| 5 | `zuraffa_auth_macos` | Adapter | `zuraffa_auth`, `_platform` | Resolves against 1 and 2 |
| 6 | `zuraffa_auth_firebase` | Flutter adapter | `zuraffa_auth`, `_platform` | Plugin plumbing; Flutter toolchain lane |

Sources: [scripts/publish.sh](scripts/publish.sh#L3-L36), [PUBLISH.md](PUBLISH.md#L5-L22), [packages/zuraffa_auth_android/pubspec.yaml](packages/zuraffa_auth_android/pubspec.yaml#L1-L10)

The dry-run gate inside this stage is where the release policy is most sharply expressed. `dart pub publish --dry-run` exits non-zero for **warnings as well as errors**, and the most common warning is a stale per-package CHANGELOG — exactly the condition the propagation stage can leave behind. The script therefore captures output with `|| true`, prints the tail for the operator, and aborts only when the output matches a validation-error pattern. The repository's issue tracker reference (`#19`) is the reason this is deliberate: a cosmetic warning must not block a release, but a validation error must. Note the asymmetry with CI, examined below, in how "error" is detected.

Sources: [scripts/publish.sh](scripts/publish.sh#L20-L29), [.github/workflows/test.yml](.github/workflows/test.yml#L102-L126)

## Stage Four: Merge, Tag, and Branch Disposal

`push_to_master.sh` discovers the release branch by globbing `publish-*` and taking the first match, derives the version by stripping the prefix, and — unless `-f` is passed — asks for interactive confirmation. It then verifies the branch actually has commits beyond master (`git rev-list master..$BRANCH`), performs a `--no-ff` merge with a descriptive message, tags, pushes master with `--tags`, and under `-f` deletes the branch locally and on the remote. The `--no-ff` merge is what preserves the release as a discrete, revertable unit in history rather than letting it dissolve into linear commits.

One convention mismatch is visible in the repository state and worth deciding on before the next release: the script tags with the bare version (`git tag "$VERSION"`), while the existing tags in this checkout are `v1.0.0` and `v1.1.1`. The next run of this script will therefore introduce a second, `v`-less tag namespace alongside the historical one. Pick one and align either the script or the tag list; nothing in the pipeline consumes the tag, so this is a cosmetic break that becomes expensive only once consumers start pinning by tag.

Sources: [scripts/push_to_master.sh](scripts/push_to_master.sh#L6-L23), [PUBLISH.md](PUBLISH.md#L19-L22)

## Environment Seam: Why `strip_fleet_overrides.sh` Is a Release Concern

The committed member pubspecs carry `dependency_overrides` that resolve fleet siblings to `../../../zuraffa` and `../../../zuraffa_session` — paths that exist only where the maintainer keeps side-by-side checkouts, and which the external fleet tool regenerates on every bump, making any local pubspec edit non-durable. The strip script removes **only** stanzas whose path climbs three or more levels, implemented as a Python regex over every `packages/*/pubspec.yaml` and `packages/*/example/pubspec.yaml`, then verifies no `../../../` survives and exits 1 if one does. In-repo overrides (`path: ../zuraffa_auth`, `path: ../zuraffa_auth_platform`) and the fleet-wide `dependency_overrides: xml: 7.1.0` pin are intentionally preserved, because per-member hygiene tests pin them. The operation is idempotent and therefore safe both in CI, where the workflow runs it before every member job, and on a fresh developer clone. Its relevance to the release path is direct: `publish --dry-run` must run on a resolvable graph, and although pub ignores `dependency_overrides` when assembling the published archive, resolution still has to succeed locally first.

Sources: [scripts/strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L62), [.github/workflows/test.yml](.github/workflows/test.yml#L61-L81), [packages/zuraffa_auth/pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L37-L40)

`restore_dev_setup.sh` is the counterweight: a two-line no-op that prints "Nothing to restore" and explains that this repository publishes straight from its committed state. The 7-line file is documentation-as-code — it exists so the pipeline's symmetry is explicit rather than implied, and so nobody writes a path-to-versioned conversion step that this repo does not need.

Sources: [scripts/restore_dev_setup.sh](scripts/restore_dev_setup.sh#L1-L7), [PUBLISH.md](PUBLISH.md#L56-L60)

## CI Mirror and the Error-Detection Asymmetry

The workflow reproduces the release gates on every push and PR: a `fleet-version-consistency` job, then a package matrix over all six members with `fail-fast: false` so a failure is attributed to a named package. Each member job strips fleet overrides, resolves (`flutter pub get` for the Firebase member, `dart pub get --no-example` otherwise), analyzes with `--fatal-infos` over `lib test`, tests with concurrency capped at 2, and finishes with a publish dry-run that blocks on validation errors only. The dry-run step encodes a three-way decision that the release script does not: exit `65` means warnings-only and must pass; any **other** non-zero exit means the dry-run could not complete (network, proxy, TLS) and must fail rather than silently pass; and the error text match covers both the modern `Package validation found the following N errors:` phrasing and the legacy `Package has N error.` summary.

| Concern | `scripts/publish.sh` | `.github/workflows/test.yml` |
|---|---|---|
| Dry-run non-zero handling | `|| true`, then text match only | Exit 65 → pass; other non-zero → fail |
| Error text patterns | `Package has N error` \| `N errors?$` | `found the following N errors:` \| `Package has N error` |
| Scope | Real upload, `--force` | Validation only, no upload |
| Already-published skip | Yes, via pub.dev API | Not applicable |
| Matrix attribution | Sequential, aborts on first failure | Per-package job, `fail-fast: false` |

Sources: [scripts/publish.sh](scripts/publish.sh#L20-L29), [.github/workflows/test.yml](.github/workflows/test.yml#L31-L126)

That asymmetry is a live weakness, not a stylistic difference. The publish script's pattern set omits the modern `found the following N errors:` phrasing that the workflow explicitly added for Dart 3.13.x, so on a current toolchain a package with genuine validation errors can pass the release gate and reach `dart pub publish --force`. The workflow would catch it, which makes the CI dry-run a **prerequisite** of a release in practice even though `PUBLISH.md` presents the steps as a linear five-item list. Rehearse the whole gate offline first — `local_ci.sh` parses `.github/workflows/*` at run time and executes the same jobs and steps in order, so it cannot drift from the workflow it mirrors.

Sources: [.github/workflows/test.yml](.github/workflows/test.yml#L107-L126), [scripts/local_ci.sh](scripts/local_ci.sh#L1-L12), [PUBLISH.md](PUBLISH.md#L24-L30)

## Documented Drift to Reconcile Before the Next Release

Three divergences between prose and code are verifiable in the current tree, and each has a one-line fix. `PUBLISH.md` lists five packages in publish order while every script and the CI matrix carry six — `zuraffa_auth_firebase` is missing from the documented order. The README install guide sits at `^7.3.2` against a `7.6.1` fleet, which fails the mono-version gate. And the publish script's dry-run error detection lags the workflow's Dart 3.13.x pattern. None of these block a release by themselves; together they mean the documented pipeline and the executable pipeline are not the same pipeline, which is the condition under which release incidents happen.

Sources: [PUBLISH.md](PUBLISH.md#L8-L15), [scripts/publish.sh](scripts/publish.sh#L9-L9), [README.md](README.md#L36-L45), [scripts/check_fleet_versions.sh](scripts/check_fleet_versions.sh#L35-L38)

## Operational Checklist

| Step | Command | Precondition | Failure signal |
|---|---|---|---|
| 0 | `./scripts/local_ci.sh` | Clean clone, Dart/Flutter on PATH | Any step non-zero |
| 1 | Fleet bump + root `## <version>` entry at TOP | Sibling fleet checkout | Missing entry → synthesized stub |
| 2 | `./scripts/prepare_for_publish.sh <version>` | Clean tree, no existing branch | `Working tree is dirty`, non-semver |
| 3 | `git push origin publish-<version>` | Commit from step 2 | Rejected non-fast-forward |
| 4 | `bash scripts/publish.sh` | 10–30 min budget | `Dry-run failed … (validation errors)` |
| 5 | `bash scripts/push_to_master.sh -f` | Branch ahead of master | `no commits beyond master` |

Sources: [PUBLISH.md](PUBLISH.md#L17-L30), [scripts/prepare_for_publish.sh](scripts/prepare_for_publish.sh#L14-L23), [scripts/publish.sh](scripts/publish.sh#L24-L36), [scripts/push_to_master.sh](scripts/push_to_master.sh#L9-L22)

## Where to Go Next

The release pipeline is the last mechanical stage of a chain that begins with local verification: [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) covers step 0 in depth, and [Package Hygiene, Mono-Version Checks, and Publish Dry-Run Gates](5-package-hygiene-mono-version-checks-and-publish-dry-run-gates) covers the per-package validation surface that both the workflow and `publish.sh` consume. For the governance layer that constrains what a release may contain, see [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar) and [Spec-Grammar Conformance Guard and Semantic Freeze](24-spec-grammar-conformance-guard-and-semantic-freeze). The conventions that surround a release commit — the misfire rule, package-level fixes, and the PR pool — are documented in [Repository Conventions: Misfire Rule, Package-Level Fixes, and PR Pool](27-repository-conventions-misfire-rule-package-level-fixes-and-pr-pool).