This page is a practical guide to `scripts/local_ci.sh` — the single command that reproduces this repository's entire GitHub Actions gate on your own machine. It covers why the script exists, how it stays faithful to the real workflow without duplicating it, exactly what the gate runs for the Zuraffa Auth fleet, how to invoke and read it, and — just as importantly — the precise boundary where local execution stops matching CI and says so out loud. By the end you will be able to answer "is CI green?" locally, with a real exit code, before you ever push.

## Why the Gate Runs on Your Machine
GitHub Actions is billing-blocked on the private repositories in this ecosystem: every workflow run terminates in roughly three seconds with **zero steps executed**, so a red check in the pull-request UI is noise rather than signal. `local_ci.sh` exists to restore meaning to that check by running the identical step set locally, where "is CI green?" has a truthful answer and a real exit status. The design constraint that shapes everything else is anti-drift: the script deliberately does **not** keep a second copy of the gate, because a hand-maintained copy would silently diverge from the workflow it claims to mirror. Sources: [local_ci.sh](scripts/local_ci.sh#L1-L12), [AGENTS.md](AGENTS.md#L154-L173)

Instead of duplicating the workflow, the script parses `.github/workflows/*` at run time, selects the workflow that runs for the event being simulated (default `pull_request`), and executes its jobs and steps in declaration order. The consequence is structural: edit the workflow and the next local run changes with it, with no second artifact to keep in sync. The header states this contract explicitly, and the runtime code honors it by reading and interpreting the YAML rather than embedding any step logic. Sources: [local_ci.sh](scripts/local_ci.sh#L8-L12), [local_ci.sh](scripts/local_ci.sh#L2097-L2120)

## The Execution Pipeline
Before reading the diagram, note the two-phase shape of the run: a **selection phase** that resolves *which* workflow and *which* jobs to execute, and an **execution phase** that walks each job's matrix combinations and steps, classifying each step as run, checked, skipped, advisory, local-only, or failed. The pipeline below traces that flow from argument parsing through to the summary ledger and the process exit code.

```mermaid
flowchart TD
    A["main(argv)<br/>parse flags"] --> B{"--list?"}
    B -- yes --> L["do_list(): workflows,<br/>triggers, jobs"]
    B -- no --> C["run(args)"]
    C --> D["pick_workflow(files, event)<br/>gate-name heuristic"]
    D --> E["parse_workflow(): YAML subset"]
    E --> F["Runner.run()"]
    F --> G["job_order(): topological<br/>(needs-aware)"]
    G --> H["run_job -> expand_matrix<br/>(cross product + include/exclude)"]
    H --> I["run_combo: if:, runs-on,<br/>container notes"]
    I --> J["run_step"]
    J --> K{"uses: or run:"}
    K -- uses --> M["run_uses:<br/>toolchain assert / no-op / skip"]
    K -- run --> N["expand ${{ }}<br/>probe GitHub context"]
    N --> O["stream_command<br/>(mask secrets to ***)"]
    O --> P{"exit 0?"}
    P -- yes --> Q["ran++"]
    P -- no --> R{"all paths CI-absent?"}
    R -- yes --> S["local-only"]
    R -- no --> T["fail()<br/>continue-on-error aware"]
    M --> U["summary() ledger"]
    Q --> U
    S --> U
    T --> U
    U --> V["exit 1 if any failed else 0"]
```

The selection phase is where the "no drift" promise is enforced: `pick_workflow` filters workflows by whether the simulated event appears in their triggers, then prefers gate-looking names (`ci`, `test`, `build`, `analyze`, …) over automation names (`release`, `label`, `bot`, …) so a local run never accidentally invokes a publishing or labeling bot. The execution phase then expands `strategy.matrix` as a true cross product with `include` merging and `exclude` dropping, exactly as GitHub does, and orders jobs topologically by `needs`. Sources: [local_ci.sh](scripts/local_ci.sh#L1984-L2015), [local_ci.sh](scripts/local_ci.sh#L1870-L1918), [local_ci.sh](scripts/local_ci.sh#L1932-L1949)

## What This Repository's Gate Actually Runs
For this repository the auto-selected gate is `.github/workflows/test.yml`, which declares two jobs. The first, `fleet-version-consistency`, runs a single script that enforces the mono-version policy as a hard gate. The second, `test`, is a package matrix over all six federated members, so a failing member is named by its own job rather than buried in a shared log. Sources: [test.yml](.github/workflows/test.yml#L22-L46), [check_fleet_versions.sh](scripts/check_fleet_versions.sh#L1-L9)

| Job id | Matrix axis | Key steps (in order) | Purpose |
|---|---|---|---|
| `fleet-version-consistency` | none | checkout → `check_fleet_versions.sh` | Assert every member shares one fleet version, `zuraffa` rides at `^<version>`, README names it |
| `test` | `package` ∈ {`zuraffa_auth`, `zuraffa_auth_platform`, `zuraffa_auth_android`, `zuraffa_auth_ios`, `zuraffa_auth_macos`, `zuraffa_auth_firebase`} | checkout → flutter-action → strip overrides → pub get → analyze → test → publish dry-run | Per-member analyze + test + publish validation |

The `test` job carries one conditional wrinkle worth understanding before you read a local run: the `zuraffa_auth_firebase` member is the only Flutter plugin in the family, so the workflow sets `IS_FLUTTER_MEMBER` and routes that one combination through `flutter pub get` / `flutter analyze` / `flutter test`, while the five pure-Dart members use `dart pub get --no-example` / `dart analyze lib test` / `dart test`. The local runner reproduces this branching faithfully because it executes the same `run:` bodies with the same matrix variable in scope. Sources: [test.yml](.github/workflows/test.yml#L31-L100), [local_ci.sh](scripts/local_ci.sh#L1064-L1111)

Two matrix behaviors are visible in this specific gate. First, the strip step runs `strip_fleet_overrides.sh` before `pub get` so the out-of-repo dev path overrides (which point at sibling checkouts that exist only on the maintainer machine) are removed on a fresh clone; the local run performs the same strip because it runs the same step body. Second, the test step caps concurrency at two (`flutter test --concurrency=2` / `dart test -j 2`) — a fleet guard against one un-capped fan starving the shared host — and the local run inherits that cap automatically. Sources: [test.yml](.github/workflows/test.yml#L61-L100), [strip_fleet_overrides.sh](scripts/strip_fleet_overrides.sh#L1-L25), [AGENTS.md](AGENTS.md#L217-L236)

## Invoking the Script
The command surface is small and mirrors the questions you actually ask during development. Every flag is parsed in `main`, and the default action — no arguments — runs the full gate for the `pull_request` event, stopping at the first hard failure unless you ask otherwise. Sources: [local_ci.sh](scripts/local_ci.sh#L2032-L2066)

| Invocation | What it does | When to reach for it |
|---|---|---|
| `./scripts/local_ci.sh` | Run every job of the `pull_request` workflow, in order | The default "is CI green?" check before pushing |
| `./scripts/local_ci.sh --plan` (alias `--dry-run`) | Print every step that *would* run; execute nothing | Inspecting the gate without side effects |
| `./scripts/local_ci.sh --list` | List workflows, their triggers, and their jobs | Discovering what gates exist in a repo |
| `./scripts/local_ci.sh --job test` | Run one job by id | Iterating on a single failing member |
| `./scripts/local_ci.sh --event push` | Simulate the `push`-triggered workflow | Checking the master/main gate specifically |
| `./scripts/local_ci.sh --workflow .github/workflows/ci.yml` | Force a specific workflow file | Bypassing the auto-pick heuristic |
| `./scripts/local_ci.sh --keep-going` | Do not stop at the first failure | Collecting all failures in one pass |
| `./scripts/local_ci.sh -v` (alias `--verbose`) | Echo each command before running it | Debugging what the runner actually executes |
| `./scripts/local_ci.sh --strict` | Count local-only failures as real | Reproducing CI's clean-checkout verdict exactly |
| `./scripts/local_ci.sh --allow-outside-clone` | Run clone steps that would overwrite a sibling checkout | Rare; when you truly want the clone to proceed |

Under `--plan`, the runner prints each step's resolved command and returns before executing it, so the plan is a faithful dry-run of the same code path rather than a separate listing. The `--list` mode short-circuits even earlier, parsing each workflow only far enough to print its triggers and job ids. Sources: [local_ci.sh](scripts/local_ci.sh#L1381-L1390), [local_ci.sh](scripts/local_ci.sh#L2074-L2094)

## Reading the Run: The Summary Ledger
Every run ends with a one-line ledger followed by itemized lists, and the process exit code is derived from exactly one field in it. The ledger counts steps that ran, toolchain assertions that were checked or pinned, rust cross-targets verified, and the four non-failing classifications — skipped, advisory, local-only, and failed — so you can tell at a glance whether a green run is genuinely complete or merely free of hard failures. Sources: [local_ci.sh](scripts/local_ci.sh#L1666-L1679), [local_ci.sh](scripts/local_ci.sh#L2154-L2158)

| Ledger field | Meaning | Blocks the gate? |
|---|---|---|
| `ran` | Steps executed and exited 0 | No — these passed |
| `checked` / `pinned` | Toolchain/no-op `uses:` assertions satisfied | No |
| `targets` | Rust cross-targets verified present | No |
| `skipped` | Steps not run (missing context, no local equivalent, Windows runner) | No |
| `advisory` | `continue-on-error` failures, version mismatches | No |
| `local-only` | Failures naming only gitignored/untracked paths CI never sees | No (unless `--strict`) |
| `failed` | Hard failures | **Yes — exit 1** |

The exit contract is deliberately narrow: the script returns `0` only when the `failed` list is empty, and `1` otherwise, so any red gate is a real repository problem rather than a host artifact. When a step fails without `--keep-going`, the runner prints the summary immediately and exits, which is why the default single-failure stop still gives you the full accounting. Sources: [local_ci.sh](scripts/local_ci.sh#L1412-L1437), [local_ci.sh](scripts/local_ci.sh#L2158-L2158)

## The Fidelity Boundary: What It Reproduces and What It Declares
The script's honesty is its most important feature: rather than guessing at a value it cannot know, it prints the limitation at startup and classifies the affected step as skipped with a stated reason. The table below is the complete contract of what local execution cannot mirror, and the concrete behavior the runner substitutes for each — this is the mental model you need to interpret any non-`ran` line in a run. Sources: [local_ci.sh](scripts/local_ci.sh#L26-L56), [AGENTS.md](AGENTS.md#L175-L211)

| CI reality | Local behavior | Where enforced |
|---|---|---|
| `ubuntu-latest` (Linux) | Runs on the host; `sudo apt-get install` becomes a local presence probe via `APT_EQUIVALENTS`; unknown packages warn, never silently pass | `apt_step` |
| `${{ secrets.* }}`, `${{ inputs.* }}`, `${{ vars.* }}`, `${{ steps.* }}`, `${{ needs.* }}`, `${{ github.event.* }}` | Step is **skipped** with the reason printed; an `env:` entry needing context is exported **empty**, never as literal `${{ … }}` text | `run_step` probe |
| `uses:` toolchain setups (`setup-dart`, `flutter-action`, `rust-toolchain`, …) | Not executed — the local tool is asserted to exist and its version compared to the workflow's pin | `assert_toolchain` |
| `uses:` checkout / cache / artifact / codecov | Noted as a no-op (checkout with `path:` is staged as a symlink) | `run_uses` |
| Any other `uses:` action | Skipped by name | `run_uses` |
| `container:` jobs | Run on the host toolchain, with a printed note | `run_combo` |
| `cargo … --target <triple>` | A rustup toolchain carrying every target is used via the proxy; if none carries them the step is skipped; no rust toolchain at all is a **failure** | `cross_target_verdict` |
| `continue-on-error: true` | Advisory locally, exactly as in CI | `fail` |
| Clean CI checkout vs. local gitignored/untracked paths | A failure naming only such paths is reported **local-only**; `--strict` counts it | `ci_absent_hits` |
| Windows runner | Job skipped outright | `run_combo` |

The GitHub-context rule is the one that most often surprises newcomers, so it is worth restating precisely: a `run:` body that references any unavailable context is skipped rather than executed with a fabricated value, and the reason names the first few unresolved expressions. This is why a step that is green in CI can appear as `skipped` locally — the runner refuses to lie about a value it does not have. Sources: [local_ci.sh](scripts/local_ci.sh#L1221-L1233), [local_ci.sh](scripts/local_ci.sh#L1116-L1130)

## Supplying Secrets for Real
Secrets are the single exception to the skip-on-missing-context rule: an operator can supply them for real, and the runner resolves `${{ secrets.<NAME> }}` to the supplied value. Two mechanisms exist — `LOCAL_CI_SECRET_<NAME>=…` for a one-off inline value, and `LOCAL_CI_SECRETS="<NAME>,…"` to read each named variable from the ambient environment. The accounting is honest in both directions: the report states which secrets resolved for real and which were blanked, names are printed but values are never echoed, and any value a step prints is masked to `***` in both the echoed and captured output, exactly as GitHub masks it in a run log. Sources: [local_ci.sh](scripts/local_ci.sh#L34-L39), [local_ci.sh](scripts/local_ci.sh#L394-L426), [local_ci.sh](scripts/local_ci.sh#L1690-L1714)

A subtlety protects against false confidence: a secret is only counted as "real" at the point its resolved value is actually used — an `env:` entry that was blanked by a sibling unresolved reference, or a body skipped for missing context, never reports its secret as real. This prevents a run from claiming a credential was live when the step that would have consumed it never executed. Sources: [local_ci.sh](scripts/local_ci.sh#L429-L439), [local_ci.sh](scripts/local_ci.sh#L1234-L1252)

## Troubleshooting
The following table maps the most common confusing outcomes to their cause and the correct response, so a surprising line in the ledger is actionable rather than mysterious.

| Symptom | Likely cause | What to do |
|---|---|---|
| A step shows `SKIP … needs GitHub context` | The body references unavailable `${{ … }}` | Expected on a private repo; supply the secret if it is one, otherwise treat as CI-only |
| `flutter is NOT installed` / `dart is NOT installed` | A toolchain assertion failed | Install the tool; this would fail in CI too |
| A red step appears but the ledger says `local-only` | Failure names only gitignored/untracked paths | Safe to ignore, or pass `--strict` to reproduce CI's clean checkout |
| `SKIP … would clone over an existing local checkout` | A bootstrap clone targets a real sibling dir | Leave it; pass `--allow-outside-clone` only if you intend to overwrite |
| A cargo step is `SKIP … no local toolchain carries the target` | Missing rust cross-target std | Run `rustup target add <target>`, or put a rustup-managed cargo first on `PATH` |
| The run stops after the first failure | Default fail-fast | Re-run with `--keep-going` to collect every failure |
| `note: no workflow runs on <event>` | The event is not a declared trigger | The runner fell back to a workflow with any trigger; use `--workflow` to be explicit |

The overarching interpretive rule is simple: `failed` is the only field that blocks, and every other non-`ran` classification is the script being explicit about a host fact rather than a repository defect. When in doubt, re-run with `-v` to see the exact resolved command, and `--plan` to confirm the step set before executing anything. Sources: [local_ci.sh](scripts/local_ci.sh#L1502-L1504), [local_ci.sh](scripts/local_ci.sh#L1287-L1309), [local_ci.sh](scripts/local_ci.sh#L1402-L1409)

## Where to Go Next
Having a trustworthy local gate is the foundation for the rest of the environment workflow. The natural next step is to understand the fresh-clone setup that the gate's strip step depends on — read [Fresh-Clone Setup and the Fleet Override Strip](3-fresh-clone-setup-and-the-fleet-override-strip) to see why `strip_fleet_overrides.sh` runs before `pub get`. To see the gate's test step in action against real behavior, continue to [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing). When a green local gate is not enough and you are ready to ship, the version-consistency job you saw here is enforced again by [Mono-Version Release Pipeline: Version Gates, Changelog Propagation, Publish Order](28-mono-version-release-pipeline-version-gates-changelog-propagation-publish-order). Finally, for the conventions that govern what belongs in a fix and how failures are triaged, see [Repository Conventions: Misfire Rule, Package-Level Fixes, and the PR Pool](29-repository-conventions-misfire-rule-package-level-fixes-and-the-pr-pool).