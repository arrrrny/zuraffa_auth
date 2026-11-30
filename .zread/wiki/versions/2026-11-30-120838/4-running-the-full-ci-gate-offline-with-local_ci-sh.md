This page is a beginner's walkthrough of the single command that answers "would CI be green?" without waiting on GitHub: `./scripts/local_ci.sh`. It covers what the script actually executes, how to read its output, every flag it accepts, the handful of things it honestly refuses to fake, and how to react when it turns red. Scope is deliberately narrow — the gate itself, not the packages it checks.

## Why This Script Exists

GitHub Actions is billing-blocked on this repo's private remotes, so every workflow run ends in roughly three seconds with **zero steps executed**. A red check in that state is noise, not signal, which means the repository has no working feedback loop unless you reproduce the gate on your own machine. `scripts/local_ci.sh` is that reproduction: it runs the same jobs and steps, in the same order, and exits 0 only when every executed step passed.

Sources: [local_ci.sh](scripts/local_ci.sh#L1-L12), [AGENTS.md](AGENTS.md#L153-L159)

The design decision that makes this trustworthy is that the script is **not a second copy of the workflow**. At run time it parses `.github/workflows/*.yml`, selects the workflow that would run for the event you are simulating, and executes its jobs and steps in order. Edit the workflow and the local run changes with it, so there is nothing to keep in sync and nothing to drift.

Sources: [local_ci.sh](scripts/local_ci.sh#L8-L12), [local_ci.sh](scripts/local_ci.sh#L70-L76)

One clarification on the word "offline": it means *without a GitHub runner*, not *without a network*. The gate still runs `dart pub get` and `dart pub publish --dry-run`, both of which need registry access; if the dry-run cannot complete because of network, proxy, or TLS trouble, the gate fails loudly rather than passing by default.

Sources: [test.yml](.github/workflows/test.yml#L75-L81), [test.yml](.github/workflows/test.yml#L107-L118)

## What You Need Installed First

The script itself is a thin Bash wrapper that immediately hands off to `python3`, so Python 3 is a hard requirement alongside Bash and Git. The toolchain requirements come from the workflow it replays: the pure-Dart members need a Dart SDK matching `^3.11.0`, and the Firebase member needs Flutter (`>=3.35.0`) because its plugin plumbing cannot resolve under plain `dart` tooling.

| Requirement | Needed for | How the gate checks it |
| --- | --- | --- |
| `python3` | The script itself (it `exec`s Python) | Fails immediately if absent |
| `bash`, `git` | Shell steps; repo root and checkout-state detection | Root discovery falls back to the script's parent directory |
| Dart SDK `^3.11.0` | 5 of 6 matrix members | `flutter-action`/`setup-dart` becomes a version assertion |
| Flutter `>=3.35.0` | `zuraffa_auth_firebase` only | Same assertion path; `channel: stable` is accepted as "default" |
| Network access | `pub get`, `publish --dry-run` | A dry-run that cannot complete is a failure, not a pass |

Sources: [local_ci.sh](scripts/local_ci.sh#L58-L70), [pubspec.yaml](packages/zuraffa_auth/pubspec.yaml#L9-L10), [zuraffa_auth_firebase/pubspec.yaml](packages/zuraffa_auth_firebase/pubspec.yaml#L7-L14), [local_ci.sh](scripts/local_ci.sh#L1555-L1565)

A missing tool is treated as a genuine failure with a blunt message — "`<tool>` is NOT installed — this step would fail in CI too" — because unlike a missing cross-compile target, an absent Dart or Flutter is a fact about the repository's ability to build, not about your host's optional extras.

Sources: [local_ci.sh](scripts/local_ci.sh#L1555-L1558)

## The Shape of This Repo's Gate

Before running anything, hold the whole gate in mind. This repository declares two jobs: a single **fleet version consistency** check, and a **test** job fanned out over a six-member package matrix. The local runner expands that matrix as a cross product exactly as GitHub does, so one invocation produces 44 step executions — 2 in the version job and 7 in each of the 6 matrix jobs.

```mermaid
flowchart TD
    A["./scripts/local_ci.sh"] --> B["Parse .github/workflows/*"]
    B --> C["Pick workflow for event<br/>(default: pull_request)"]
    C --> D["Order jobs<br/>(needs-aware, declaration order)"]
    D --> E["job 1: fleet-version-consistency<br/>checkout → check_fleet_versions.sh"]
    D --> F["job 2: test<br/>matrix expanded to 6 members"]
    F --> G["per member: checkout → flutter-action<br/>→ strip overrides → pub get<br/>→ analyze → test → publish dry-run"]
    E --> H["Summary + exit code"]
    G --> H
```

Sources: [local_ci.sh](scripts/local_ci.sh#L1932-L1949), [local_ci.sh](scripts/local_ci.sh#L1870-L1918), [test.yml](.github/workflows/test.yml#L22-L52)

The two jobs check different things. The version job shells out to `scripts/check_fleet_versions.sh`, which asserts that all six members publish at one fleet version, that each constrains `zuraffa` as `^<version>`, and that the README install guide names the same version. The test job is the per-package analyze/test/publish lane, and it carries an `IS_FLUTTER_MEMBER` env expression that the local runner resolves itself, so each member gets the right tool (`flutter` for Firebase, `dart` for the rest) without any manual branching on your side.

Sources: [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L20), [test.yml](.github/workflows/test.yml#L46-L52), [local_ci.sh](scripts/local_ci.sh#L1113-L1162)

Each matrix member runs the same seven steps, and two of them exist purely to make a fresh clone behave like CI. The override strip removes only the two out-of-repo dev path stanzas (`../../../zuraffa`, `../../../zuraffa_session`) that exist on the maintainer machine and nowhere else, and it is idempotent. Then `pub get`, `analyze --fatal-infos lib test`, `test` at concurrency 2, and a publish dry-run that blocks on validation errors only.

Sources: [test.yml](.github/workflows/test.yml#L69-L100), [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L45-L62)

Note the concurrency detail: the checked-in `dart_test.yaml` declares `concurrency: 4`, while the gate always passes `-j 2` on the command line. The fleet guard caps test concurrency at 2 because one uncapped fan-out once starved the shared host, and the workflow carries the same flags the guard mandates.

Sources: [dart_test.yaml](packages/zuraffa_auth/dart_test.yaml#L4-L5), [AGENTS.md](AGENTS.md#L217-L236)

## Start Safely: `--list` and `--plan`

Your first two invocations should change nothing. `--list` prints the workflows it found, their triggers, and their job ids — the fastest way to confirm the script has located this repo's gate at all. `--plan` prints every step that would run, with the exact shell body it would execute, and then executes nothing.

```bash
./scripts/local_ci.sh --list    # workflows, triggers, jobs
./scripts/local_ci.sh --plan    # every step that would run; nothing runs
```

Sources: [local_ci.sh](scripts/local_ci.sh#L14-L22), [local_ci.sh](scripts/local_ci.sh#L2074-L2094)

Be aware of one subtlety in plan mode: `run:` bodies are printed and skipped, but the *presence probes* still happen — a `uses:` toolchain step still asks the local `dart`/`flutter` for its version, and an `apt-get` step still probes for its local equivalent. Plan mode is therefore "do not run the build", not "touch nothing at all".

Sources: [local_ci.sh](scripts/local_ci.sh#L1254-L1256), [local_ci.sh](scripts/local_ci.sh#L1381-L1390)

## Running the Whole Gate

With no arguments the script picks the workflow that runs on `pull_request`, replays every job in order, and stops at the first hard failure. That default is the command you will use most:

```bash
./scripts/local_ci.sh
```

Sources: [local_ci.sh](scripts/local_ci.sh#L2032-L2035), [local_ci.sh](scripts/local_ci.sh#L1984-L2015)

The startup banner tells you exactly what it decided, so you never have to guess which workflow was chosen or which event was simulated: the repo root, the workflow path and name, the simulated event, and an explicit statement that CI runs `ubuntu-latest` while this run uses your local platform. If the auto-pick had to fall back to a non-obvious workflow, a `note:` line says why.

Sources: [local_ci.sh](scripts/local_ci.sh#L2122-L2137)

Every step runs under `bash -e -o pipefail` with `CI=true` and `GITHUB_ACTIONS=true` set, plus `GITHUB_WORKSPACE` pointing at the repo root — which is precisely why the workflow's `$GITHUB_WORKSPACE/scripts/strip_fleet_overrides.sh` step resolves locally without modification. Output is streamed live, so a long `dart test` reads like a normal terminal run rather than a captured blob.

Sources: [local_ci.sh](scripts/local_ci.sh#L1348-L1379), [local_ci.sh](scripts/local_ci.sh#L1690-L1714)

Exit status is the contract you can wire into anything else: `0` when every executed step passed, `1` when any step failed, and `2` for usage errors such as an unknown flag or a missing `.github/workflows` directory.

Sources: [local_ci.sh](scripts/local_ci.sh#L57-L58), [local_ci.sh](scripts/local_ci.sh#L2069-L2082), [local_ci.sh](scripts/local_ci.sh#L2154-L2158)

## Reading the Output

The summary line is a fixed census of the run, and each category means something specific. Learning these seven words is most of the skill of using this tool.

| Token in summary | Meaning | Does it fail the gate? |
| --- | --- | --- |
| `ran` | Steps executed and exited 0 | No |
| `checked/pinned` | `uses:` steps verified locally (checkout no-op, toolchain version assertion) | No |
| `target(s) verified` | Rust cross targets confirmed present | No |
| `skipped` | Step could not be reproduced (GitHub context, Windows runner, unknown action) | No |
| `advisory` | `continue-on-error` failure, or a local/CI version mismatch | No |
| `local-only` | Failure naming only gitignored/untracked paths CI never sees | No (unless `--strict`) |
| `failed` | Real failures | **Yes** |

Sources: [local_ci.sh](scripts/local_ci.sh#L995-L1001), [local_ci.sh](scripts/local_ci.sh#L1666-L1679)

A skip is never silent and never a guess. When a step needs `${{ secrets.* }}`, `${{ inputs.* }}`, `${{ vars.* }}`, `${{ steps.* }}`, `${{ needs.* }}`, or `${{ github.event.* }}`, the step is skipped with the missing context named, rather than run with an invented value. Likewise `uses:` actions are not executed: toolchain setups become a version assertion against your local tool, checkout/cache/artifact actions are noted as no-ops, and anything else is skipped by name.

Sources: [local_ci.sh](scripts/local_ci.sh#L368-L372), [local_ci.sh](scripts/local_ci.sh#L1211-L1233), [local_ci.sh](scripts/local_ci.sh#L1481-L1504)

Two behaviors exist specifically to stop the tool from crying wolf. A failure whose every mentioned path lives in a gitignored or untracked directory is reported as **local-only**, because CI's clean checkout does not contain those files at all. And a step that would `git clone` over an existing sibling checkout outside this repo is skipped, since cloning over it would move someone else's HEAD.

Sources: [local_ci.sh](scripts/local_ci.sh#L1399-L1409), [local_ci.sh](scripts/local_ci.sh#L1717-L1731), [local_ci.sh](scripts/local_ci.sh#L1263-L1274)

## Every Flag

| Flag | Effect |
| --- | --- |
| *(none)* | Run every job of the `pull_request` workflow, stop at first failure |
| `--plan` / `--dry-run` | Print every step and its command; run no `run:` bodies |
| `--list` | List workflows, triggers, and job ids, then exit |
| `--job <id>` | Run one job by id (e.g. `--job test`, `--job fleet-version-consistency`) |
| `--event <name>` | Simulate a different trigger (e.g. `--event push`) |
| `--workflow <path>` | Force a specific workflow file |
| `--keep-going` | Do not stop at the first failure; report all of them |
| `-v` / `--verbose` | Echo each command before running it |
| `--strict` | Count local-only failures as real failures |
| `--allow-outside-clone` | Run clone steps even when they would overwrite a sibling checkout |
| `-h` / `--help` | Print the embedded usage header |

Sources: [local_ci.sh](scripts/local_ci.sh#L2032-L2066), [local_ci.sh](scripts/local_ci.sh#L14-L24)

`--keep-going` is the flag to reach for on a first honest assessment of a clone, because the default fail-fast behavior prints the summary and exits at the first red step, hiding everything behind it. `--job` is the tight loop while fixing one package: `--job test` still expands the full matrix, so combine it with awareness that you are running six members, not one.

Sources: [local_ci.sh](scripts/local_ci.sh#L1434-L1437), [local_ci.sh](scripts/local_ci.sh#L1034-L1042)

## Supplying a Secret for Real

Secrets are the one piece of GitHub context you can genuinely provide. `LOCAL_CI_SECRET_<NAME>=…` resolves `${{ secrets.<NAME> }}` to that value, and `LOCAL_CI_SECRETS="<NAME>,…"` reads each named variable from your ambient environment. A name listed but not backed by a value is called out at startup and stays blanked — never guessed.

```bash
LOCAL_CI_SECRET_PUB_ZUZU_TOKEN=… ./scripts/local_ci.sh   # direct value
LOCAL_CI_SECRETS="PUB_ZUZU_TOKEN" ./scripts/local_ci.sh  # from the environment
```

Sources: [local_ci.sh](scripts/local_ci.sh#L374-L412), [local_ci.sh](scripts/local_ci.sh#L2130-L2137)

The report is honest about provenance without ever leaking material: it prints which secret **names** resolved for real and which were blanked, and any value a step tries to print is masked to `***` in both the echoed and the captured output, mirroring how GitHub masks a log.

Sources: [local_ci.sh](scripts/local_ci.sh#L1680-L1687), [local_ci.sh](scripts/local_ci.sh#L1690-L1698)

An `env:` entry that needs unavailable context is exported as an **empty string**, not as its literal `${{ … }}` text, and the step prints a note naming it. This matches CI, where an undefined secret resolves to `""` — so a step reading the variable as empty is explained rather than mysterious, and `set -u` scripts do not fail locally while passing in CI.

Sources: [local_ci.sh](scripts/local_ci.sh#L1116-L1143), [local_ci.sh](scripts/local_ci.sh#L1239-L1252)

## What It Refuses to Fake

The script's honesty is a feature: it prints its own limitations at startup instead of producing a green check that means nothing. Knowing them prevents the most common misread of a local run.

| Limitation | Local behavior |
| --- | --- |
| Linux vs. your host | Same step set, different platform; `sudo apt-get install` becomes a presence probe against a known-equivalent local tool |
| `uses:` actions | Not executed; toolchain setups assert the local tool's version |
| `container:` jobs | Run on the host toolchain, with a note naming the image |
| `runs-on: windows-*` | Job skipped outright — not reproducible on this host |
| `strategy.matrix` | Expanded as a cross product; `include` merges, `exclude` drops |
| `continue-on-error: true` | Advisory locally, exactly as in CI |
| Rust cross targets | A rustup toolchain carrying every target is used; none → step skipped with the `rustup target add` hint; no rust at all → failure |
| `shell:` other than bash/sh | Step skipped as not reproduced |

Sources: [local_ci.sh](scripts/local_ci.sh#L26-L56), [local_ci.sh](scripts/local_ci.sh#L1080-L1093), [local_ci.sh](scripts/local_ci.sh#L1374-L1377), [AGENTS.md](AGENTS.md#L175-L211)

The apt mapping is conservative by construction: each known package gets a real local probe, and an unknown package produces a warning rather than a silent pass or a false failure. This repo's gate installs no apt packages, so in practice you will only see this machinery if the workflow grows one.

Sources: [local_ci.sh](scripts/local_ci.sh#L638-L653), [local_ci.sh](scripts/local_ci.sh#L1577-L1603)

## When It Goes Red

| Symptom | Most likely cause | What to do |
| --- | --- | --- |
| `✗ … (dart not installed)` | Toolchain missing | Install Dart `^3.11.0`; Flutter `>=3.35.0` for the Firebase member |
| `⚠ local dart is X, workflow pins Y` | Version drift, advisory only | Align your SDK; results may differ from CI |
| `✗ … publish dry-run found validation errors` | Real packaging defect | Read the tail of the dry-run output the step printed |
| `✗ … publish dry-run could not run (exit N)` | Network/proxy/TLS blocked the dry-run | Restore registry access and re-run |
| `⚠ … LOCAL ONLY: every path … under <dir>` | Failure confined to gitignored/untracked files | Nothing to fix for CI; add `--strict` to count it |
| `SKIP would clone over an existing local checkout` | Sibling fleet checkout already present | Leave it skipped, or pass `--allow-outside-clone` |
| `SKIP needs GitHub context: …` | Step depends on secrets/inputs/vars | Supply a secret locally, or accept the skip |
| `note: working tree has uncommitted changes` | You have not committed | Commit; CI runs the committed tree |
| `✗ fleet version consistency` | A member's version or `zuraffa` constraint drifted | Re-run `--job fleet-version-consistency` after aligning versions |

Sources: [test.yml](.github/workflows/test.yml#L107-L125), [local_ci.sh](scripts/local_ci.sh#L1412-L1437), [local_ci.sh](scripts/local_ci.sh#L1571-L1573), [local_ci.sh](scripts/local_ci.sh#L2151-L2153), [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L21-L43)

Because a hard failure stops the run immediately, the fastest triage loop is `--keep-going` once to see the full damage, then `--job <id>` repeatedly while you fix, and a final bare invocation to confirm the whole gate is green.

Sources: [local_ci.sh](scripts/local_ci.sh#L1434-L1437), [local_ci.sh](scripts/local_ci.sh#L1049-L1062)

## Where to Go Next

Now that you can reproduce the gate, the natural next step is understanding the individual gates it runs — start with [Package Hygiene, Mono-Version Checks, and Publish Dry-Run Gates](5-package-hygiene-mono-version-checks-and-publish-dry-run-gates). If your clone still will not resolve dependencies, revisit [Quick Start: Dependencies, Override Stripping, and First Sign-In](2-quick-start-dependencies-override-stripping-and-first-sign-in), and if you are unsure which member you are testing, see [Choosing a Package: The Federated Family and Platform Support Matrix](3-choosing-a-package-the-federated-family-and-platform-support-matrix).