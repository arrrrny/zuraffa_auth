Contributing to `zuraffa_auth` means operating inside a tightly coordinated multi-package ecosystem where agents and human developers share build runners, dependencies, and an automated pull-request pipeline. To keep that system deterministic and auditable, the repository enforces a strict set of **operational conventions**: the **Zuraffa Misfire Rule** for surfacing and tracking unexpected failures, the **package-level fix mandate** for correcting shared defects at their architectural source, and the **forklift PR pool** contract that governs how every pull request is reviewed, fixed, and merged.

Sources: [AGENTS.md](AGENTS.md#L1-L37), [AGENTS.md](AGENTS.md#L39-L81), [AGENTS.md](AGENTS.md#L117-L133)

## How Fleet and Repository Governance Layers Fit Together

Before writing code or opening a pull request in `zuraffa_auth`, you need to understand the two-tier governance hierarchy defined at the top of the repository's `AGENTS.md`. At the top tier sits the **fleet rules file** (`~/.agents/AGENTS.md`), which is synchronized across all maintainer machines three times per day from `arrrrny/skills` via `sync-skills` inside `kimi-code-update`. That fleet file owns cross-repository mandates—such as the skills-sync rule, the English-only response rule, and the GitHub account spelling (`arrrrny` = `a` + four `r`s + `ny`). Whenever the local `AGENTS.md` and the fleet file disagree, **the fleet file wins unless the local repository file is more restrictive**. The second tier is the local `AGENTS.md`, which encodes the specific rules required by the `zuraffa_auth` federated monorepo and its orchestration pool.

Sources: [AGENTS.md](AGENTS.md#L1-L16)

```mermaid
graph TD
    Fleet["Fleet Rules (~/.agents/AGENTS.md)<br/>synced from arrrrny/skills"]
    Repo["Repository Rules (AGENTS.md)<br/>zuraffa_auth specific"]
    SpecKit["Spec Kit Extensions (.specify/extensions.yml)<br/>bug · chore · git · gh-triage · tdd"]
    Pool["Forklift PR Pool (arrrrny/forklift)<br/>Loopback Board: 127.0.0.1:8888"]

    Fleet -->|"Wins unless local is MORE restrictive"| Repo
    Repo --> Rule1["1. Zuraffa Misfire Rule<br/>Stop → Report → Workaround → Comment"]
    Repo --> Rule2["2. Package-Level Fixes<br/>Fix once in owning package + Depends on:"]
    Repo --> Rule3["3. Ephemeral /tmp Clones<br/>and Concurrency Cap = 2"]
    Pool --> Rule4["4. Forklift PR Pool<br/>Review → Apply Fixes → Merge"]
    Pool -.->|"Enforces locked status on unmet Depends on:"| Rule2
    SpecKit -->|"Files issues, applies fixes, opens PRs"| Pool
```

The repository's local `AGENTS.md` organizes these conventions into HTML-comment-delimited blocks so that tooling and agents can parse them unambiguously. The first block (`misfire-rule`) is placed at the very top as a non-negotiable hard rule, followed by the `pool-pr` block defining the three-stage PR review pipeline, the `dependency-rule` block defining both `locked` dependency scheduling and the package-level fix mandate, and the `tmp-clone`, `local-ci`, `test-concurrency`, and `dependency-bump-rule` blocks protecting the host environment.

Sources: [AGENTS.md](AGENTS.md#L19-L37), [AGENTS.md](AGENTS.md#L39-L81), [AGENTS.md](AGENTS.md#L83-L133), [AGENTS.md](AGENTS.md#L135-L151)

## The Zuraffa Misfire Rule: Stop, Report, Work Around, Document

In software engineering, a **misfire** is any unexpected failure encountered while executing a task: a failing test, a compilation error, a runtime crash, or unexpected command output. In an automated fleet where multiple agents execute tasks concurrently on shared hardware, ignoring or rationalizing a misfire causes hidden breakage in upstream packages (`zuraffa`, `zuraffa_session`) or local tooling to go untracked until it corrupts downstream results. Consequently, `AGENTS.md` establishes the **Zuraffa Misfire Rule** as a hard, non-negotiable top rule: *never skip a misfire or rationalize it away*.

Sources: [AGENTS.md](AGENTS.md#L19-L37)

The protocol branches depending on whether the failure originates in the upstream **`zuraffa` framework/toolchain** (`arrrrny/zuraffa`) or in **the repository itself** (`arrrrny/zuraffa_auth`). In both cases, you stop immediately on the very first misfire, file a structured GitHub issue, apply a temporary workaround so your task can continue, and leave an inline code comment pointing to that issue.

| Step | Action | Upstream `zuraffa` Misfire (`arrrrny/zuraffa`) | Repository Misfire (`arrrrny/zuraffa_auth`) |
| :--- | :--- | :--- | :--- |
| **1** | **STOP IMMEDIATELY** | Halt on the very first misfire encountered. | Halt on the very first misfire encountered. |
| **2** | **Report to GitHub** | Open an issue on `arrrrny/zuraffa` including: (a) the exact command that failed, (b) expected vs. actual output, and (c) root cause. | Open an issue on `arrrrny/zuraffa_auth` with full failure details. |
| **3** | **Apply a Workaround** | Continue the task using a safe alternative (e.g., skip the failing test, use an alternative approach, or mock the failing component). | Continue the task using a safe workaround to make the task pass. |
| **4** | **Comment in Code** | Add a code comment explaining the workaround applied and linking directly to the `arrrrny/zuraffa` GitHub issue. | Add a code comment explaining the workaround applied and linking to the repository issue. |

Sources: [AGENTS.md](AGENTS.md#L19-L37)

### Applying the Misfire Rule in Practice

Beginner developers can see the Misfire Rule in action in the repository's specification records. During baseline setup for feature `001-auth-port`, dependency resolution initially failed because `zuraffa_session` declared a hosted dependency on `zuraffa: ^6.0.0` while `zuraffa_auth` declared `zuraffa: path: ../zuraffa`—an unresolvable version source conflict. In addition, `zfa tdd init` scaffolded `mutation_test: ^1.0.0` (too old for the toolchain's `MutationVerifier`, which requires `^1.8.0`) and generated a TDD profile with stray trailing quotes. Following the Misfire Rule, those issues were filed as GitHub issues and resolved in the baseline hygiene phase (`tasks.md` step 4.4: *"Misfires filed as GitHub issues; PR opens referencing them"*).

Sources: [tasks.md](specs/001-auth-port/tasks.md#L8-L22), [tasks.md](specs/001-auth-port/tasks.md#L44-L50), [cycle-log.md](specs/001-auth-port/tdd/cycle-log.md#L13-L29)

It is equally important to distinguish a true **misfire** from a **correct toolchain refusal** that returns a non-zero exit code along with actionable diagnostic hints. For example, in `006-platform-core`, when `zfa tdd plan --strict-routing` rejected functional requirement traces that pointed to rows in sibling specifications (`003`/`004`/`005`) or unit requirements lacking a trace, the cycle log explicitly recorded that those were valid contract enforcements with fix hints—not misfires—and corrected the trace declarations directly.

Sources: [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L58-L75)

### Filing Misfires and Issues via Spec Kit Extensions

Rather than ad-hoc shell commands, repository issues are created and tracked through the `bug` and `chore` extensions configured in `.specify/extensions.yml`. When you run `speckit.bug.issue` or `speckit.chore.issue`, the command constructs a Markdown body from the local assessment (`assessment.md`), runs `gh issue create --label "bug"` or `--label "chore"`, and records the resulting issue number and URL in `.specify/bugs/<slug>/issue.md` or `.specify/chores/<slug>/issue.md`.

Sources: [extensions.yml](.specify/extensions.yml#L1-L10), [speckit.bug.issue.md](.specify/extensions/bug/commands/speckit.bug.issue.md#L60-L82), [speckit.chore.issue.md](.specify/extensions/chore/commands/speckit.chore.issue.md#L63-L85)

## Fix It Once, at the Package Level

Because the maintainers **own the entire Zuraffa ecosystem**, the repository enforces a strict architectural rule: a defect in a shared package is fixed **in the package that owns the behavior**, once—never patched around inside individual consumer applications. If `zuraffa_*` needs a new capability, that capability lands in the framework package (`zuraffa` or `zuraffa_session`); if a bug reproduces inside a base package of `zuraffa_auth`, the root-cause fix belongs in that base package, and all dependent packages simply consume the fixed release.

Sources: [AGENTS.md](AGENTS.md#L117-L133)

| Scenario | Anti-Pattern (Consumer-Only Patch) | Mandated Convention (Package-Level Fix) |
| :--- | :--- | :--- |
| **Missing capability in `zuraffa_*`** | Copying helper functions directly into `zuraffa_auth` or an app. | Land the capability once in the `zuraffa` framework package. |
| **Bug in a shared auth package** | Catching or bypassing the error in a single adapter or app. | Fix the root cause in the owning package (e.g., `zuraffa_auth_platform`); dependents consume the update. |
| **Fix spanning multiple packages/repos** | Opening PRs simultaneously without an ordering guarantee. | Declare `Depends on: owner/repo#123` on the issue so dependent tasks stay `locked` until the base PR merges. |

Sources: [AGENTS.md](AGENTS.md#L117-L133)

In `zuraffa_auth`, this principle drove the creation of `zuraffa_auth_platform` during feature `006-platform-core`. Originally, `zuraffa_auth_android`, `zuraffa_auth_ios`, and `zuraffa_auth_macos` each duplicated the platform channel envelope (decoding success payloads, wrapping transport errors as `channel_error`, enforcing the 30-second `timeout` window, and mapping `no_credentials` to `invalid_credentials`). Instead of patching each adapter independently, the shared envelope logic was implemented once in `packages/zuraffa_auth_platform` as `PlatformAuthEnvelope.call`, reducing each native adapter's channel to a constructor, a recoverable-code set, and a delegation call while keeping all adapter test suites byte-for-byte unchanged.

Sources: [spec.md](specs/006-platform-core/spec.md#L13-L24), [spec.md](specs/006-platform-core/spec.md#L62-L72), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L37-L44)

### Coordinating Cross-Package Fixes with `Depends on:` and `locked` Status

When a fix spans multiple packages or repositories—for example, when an update to `zuraffa_auth` or `zuraffa_auth_platform` must land on `pub.dev` before `zuraffa_auth_firebase` can be published or tested against it—you never use busy-wait retry loops. Instead, the forklift pool models waiting as a first-class task status called **`locked`**. A task is born `locked` at mint time if its declared dependencies have not yet departed their final stage, or is locked by the pool's 30-second dependency sweep with the reason recorded on the row (`dependency lock: …`).

Sources: [AGENTS.md](AGENTS.md#L83-L104)

Crucially, the dependency lock is **structurally enforced**: the pool's claim Compare-And-Swap (CAS) accepts only `queued` rows, meaning no agent decision, force-start flag, or configuration setting can move a `locked` row onto an execution lane. Only two events transition a task from `locked` back to `queued`:
1. **The 30s dependency sweep**: automatically releases the hold (`locked -> queued`) one cycle after the upstream dependency task reaches `done`.
2. **Explicit operator override**: an operator issuing `POST /tasks/<id>/dependencies` with an empty list clears the dependency set and releases the task immediately.

To ensure a dependent task is born `locked` from the moment it is ingested, you **declare the dependency at issue creation time** by adding a `Depends on:` line in the GitHub issue body:

```text
Depends on: arrrrny/zuraffa_auth#42
```

Alternatively, `./ingest.sh --depends-on "owner/repo#123, owner/other#9"` or the `dependencies` field on `POST /tasks` achieves the same structural lock at ingestion.

Sources: [AGENTS.md](AGENTS.md#L105-L132)

## The Forklift PR Pool: Automated Review, Fixes, and Merge

Every pull request opened in this repository is owned by the **forklift pool** (`arrrrny/forklift`), a local orchestration pipeline running on the host. The governing rule is absolute: **never merge or close a pull request yourself, and never merge a PR because it "looks finished."** When a PR is opened, the pool mints three tasks in a strict sequence, and that chain is the only sanctioned path from an open PR to a merged PR.

Sources: [AGENTS.md](AGENTS.md#L39-L59)

```mermaid
flowchart LR
    Open["PR Opened on GitHub<br/>(e.g. via speckit.bug.pr / speckit.chore.pr)"]
    T1["Stage 1: PR review &lt;repo&gt;#&lt;n&gt;<br/>Automated review; posts actionable findings"]
    T2["Stage 2: Apply review fixes &lt;repo&gt;#&lt;n&gt;<br/>One fixes round pushed to PR branch"]
    T3["Stage 3: Merge PR &lt;repo&gt;#&lt;n&gt;<br/>Refuses while reviewer findings are unaddressed"]
    Done["Stage 3 status = done<br/>(PR merged cleanly)"]

    Open --> T1 --> T2 --> T3 --> Done

    Manual["Manual Hand-Merge"] -.->|"Closes PR prematurely"| Guard["Pool Closed-PR Guard"]
    Guard -.->|"Kills Stage 2 task (`cancelled`)<br/>Logs: …#&lt;n&gt; is closed — cancelled, no agent started"| Dropped["Review Findings Dropped"]
```

### Why Manual Merges Break the Pipeline

If you merge a PR manually before the forklift pool has completed Stage 1 (`PR review`) and Stage 2 (`Apply review fixes`), you create a race condition that the pipeline cannot win. A manual merge merges the code onto `master` while actionable review findings are still open and closes the GitHub pull request. When the pool's dispatcher checks the PR state before starting the `Apply review fixes` agent, its **closed-PR guard** detects that the PR is already closed, cancels the fixes task (`cancelled`), logs `…#<n> is closed — cancelled, no agent started`, and drops every review finding without an owner.

Sources: [AGENTS.md](AGENTS.md#L54-L60)

| Stage Order | Task Title Pattern | Role in the Pipeline | Guard / Constraint |
| :--- | :--- | :--- | :--- |
| **1** | `PR review <repo>#<n>` | Runs automated static/dynamic review and posts actionable comments on the PR. | Must complete before Stage 2 starts. |
| **2** | `Apply review fixes <repo>#<n>` | Executes one automated fixes round and pushes the commit onto the PR branch. | Killed (`cancelled`) if the PR is closed by hand. |
| **3** | `Merge PR <repo>#<n>` | Merges the PR into the base branch once all review findings are resolved. | Refuses to run while reviewer findings are unaddressed. |

Sources: [AGENTS.md](AGENTS.md#L42-L53)

### Reading the Pool State via the Loopback Board

Instead of watching the GitHub PR page (which only shows GitHub Actions checks, not the local forklift pool's progress), you **read the pool board directly** via its loopback HTTP API. Always use the IPv4 loopback address `http://127.0.0.1:8888/tasks`—**never `localhost`**, which can resolve to IPv6 `::1` on macOS when the server binds IPv4-only. Polling this endpoint with `jq` shows one row per stage along with its current `status` and task `id`:

```bash
# the pool's board — loopback, IPv4-only (never `localhost`)
curl -s http://127.0.0.1:8888/tasks \
  | jq -r '.[] | select(.title | test("PR review|Apply review fixes|Merge PR")) \
          | [.title, .status, .id] | @tsv'
```

An agent or contributor simply waits for the process by polling this endpoint until the `Merge PR <repo>#<n>` row reads `done`. If the `Apply review fixes` row reads `failed` or `cancelled`, the PR was **not** properly reviewed and fixed: read the row's `errorMessage`, fix the underlying cause, and requeue the task by relabelling it via `POST /tasks/<id>/label`.

Sources: [AGENTS.md](AGENTS.md#L61-L81)

### Understanding Pool Task Statuses

Every row on the forklift board carries one of seven status values. Beginners should recognize which states are healthy progress, which mean waiting on a dependency, and which require operator intervention:

| Status | Meaning | Can an Agent Claim It? | What Happens Next |
| :--- | :--- | :--- | :--- |
| `queued` | Ready to be picked up onto an execution lane. | **Yes** (via claim CAS) | Wait for a pool worker to claim and start it. |
| `locked` | Blocked by an unmet `Depends on:` prerequisite. | **No** | Wait for the 30s dependency sweep to release it. |
| `running` | Currently executing on a pool worker lane. | No | Wait for execution to finish. |
| `done` | Completed successfully (`Merge PR` = `done` means merged). | No | Terminal success state. |
| `failed` | Execution failed with an error stored in `errorMessage`. | No | Read `errorMessage`, fix root cause, relabel to requeue. |
| `needsInput` | Paused by the pool awaiting operator clarification. | **No** | Operator must provide input to resume. |
| `cancelled` | Terminated (e.g., killed by the closed-PR guard). | No | Inspect why it was cancelled. |
| `paused` | Temporarily suspended by the pool. | No | Wait for the pool to resume it. |

Sources: [AGENTS.md](AGENTS.md#L71-L103)

### Opening PRs from Spec Kit Commands

When a bug fix or chore is completed in a dedicated branch (`fix/<slug>` or `chore/<slug>` created via `--branch` / `--worktree`), `speckit.bug.pr` and `speckit.chore.pr` push the branch (`git push -u origin <branch>`) and open the pull request using `gh pr create --base <base> --title "<title>" --body-file <dir>/pr-body.md`. Once `gh` prints the new PR URL, the command records the PR number and URL in `pr.md` and hands the PR off to the forklift pool without merging it manually.

Sources: [speckit.bug.pr.md](.specify/extensions/bug/commands/speckit.bug.pr.md#L57-L81), [speckit.chore.pr.md](.specify/extensions/chore/commands/speckit.chore.pr.md#L61-L85)

## Supporting Operational Rules: `/tmp` Clones, Concurrency Cap, and Upgrade Chores

Three additional rules in `AGENTS.md` work in tandem with the Misfire Rule, package-level fixes, and the PR pool to keep the shared host stable:

1. **Ephemeral `/tmp` Clones**: Every task on a PR or issue executes inside an isolated clone under `/tmp/<repo>-<pr-or-issue>` (such as `/tmp/fix-pr-42` or `/tmp/review-pr-42`), created via `git clone https://github.com/<owner>/<repo>.git /tmp/<repo>-<pr-or-issue>`. Never clone into `~/Developer` or inside the `arrrrny/forklift` checkout, as stray checkouts in `~/Developer` are indistinguishable from a developer's primary workspace.
2. **Test Concurrency Capped at 2**: Because the forklift pool runs multiple lanes concurrently on the same physical host, all Dart and Flutter test invocations must cap concurrency at `2` (`dart test -j 2` and `flutter test --concurrency=2`). An un-capped `flutter test` fan-out previously starved host services (`arrrrny/forklift#176`, load average 260).
3. **Dependency Upgrade Chore Issues**: When preparing a release, resolving `pubspec.lock` (`rm -f pubspec.lock` and `dart pub get`) aligns resolved versions with caret constraints in `pubspec.yaml`. If `dart pub outdated` reveals packages held back by constraints or transitive pins, the publish proceeds as normal, but you **must** file a GitHub `chore` issue listing the held packages, current vs. available versions, and whether a direct constraint or transitive pin holds them back.

Sources: [AGENTS.md](AGENTS.md#L135-L151), [AGENTS.md](AGENTS.md#L217-L237), [AGENTS.md](AGENTS.md#L239-L279)

## Quick Reference Checklist for Contributors

Use this reference table whenever you hit a test failure, fix a defect, or prepare a pull request in `zuraffa_auth`:

| Checkpoint | Convention Rule | Command / Artifact |
| :--- | :--- | :--- |
| **Encountering a Test/Compile Misfire** | Stop immediately; file a GitHub issue on `arrrrny/zuraffa` or `arrrrny/zuraffa_auth`; apply a workaround; link the issue in a code comment. | GitHub Issue + inline `// Workaround: see #<n>` |
| **Fixing a Shared Defect** | Fix once in the package that owns the behavior (e.g., `zuraffa_auth_platform`), never in a single consumer. | Package source + regression test in owning package |
| **Unblocking a Dependent Package** | Declare the prerequisite in the issue body so dependent tasks are born `locked`. | `Depends on: owner/repo#123` |
| **Working on a PR or Issue** | Clone into an ephemeral `/tmp` directory that is removed when the task finishes. | `git clone ... /tmp/<repo>-<task>` |
| **Running Tests Locally** | Cap test concurrency at 2 so shared host services are not starved. | `dart test -j 2` / `flutter test --concurrency=2` |
| **Opening a Pull Request** | Open the PR via `gh pr create` and wait for the forklift pool (Review → Apply Fixes → Merge). **Never hand-merge.** | `gh pr create` + Pool Board |
| **Checking PR Progress** | Poll the IPv4 loopback endpoint and verify `Merge PR <repo>#<n>` reaches `done`. | `curl -s http://127.0.0.1:8888/tasks \| jq ...` |

Sources: [AGENTS.md](AGENTS.md#L19-L151), [AGENTS.md](AGENTS.md#L217-L237)

## Where to Go Next

Now that you understand the governance rules governing misfires, package-level fixes, and the forklift PR pool, continue through the catalog to see how local verification and package selection support this workflow:
- To verify your changes locally before opening a PR, read [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh).
- To configure your local checkout so dependency resolution succeeds without sibling path overrides, read [Fresh-Clone Setup and the Fleet Override Strip](3-fresh-clone-setup-and-the-fleet-override-strip).
- To see the exact package boundaries where package-level fixes land, review [Choosing a Package: The Federated Family and Platform Support Matrix](6-choosing-a-package-the-federated-family-and-platform-support-matrix).
- To understand how regression tests prove that package-level fixes work, read [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).
- To see how merged PRs are versioned and published to `pub.dev`, continue to [Mono-Version Release Pipeline: Version Gates, Changelog Propagation, Publish Order](28-mono-version-release-pipeline-version-gates-changelog-propagation-publish-order).