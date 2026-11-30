This page introduces the operational and architectural rules that govern every contribution to `zuraffa_auth`: the **Zuraffa Misfire Rule** for handling unexpected failures without losing diagnostic context, the **package-level fix mandate** that keeps defects from being patched around in consumer apps, and the **forklift PR pool** that automates pull request review, remediation, and merging. Because `zuraffa_auth` operates as both a standalone federated package family and a component of the broader Zuraffa fleet, understanding these rules is essential before running tests, filing issues, or opening a pull request.

## How the Fleet and Repository Governance Layers Fit Together
Before diving into individual rules, you need to understand the two layers of governance that apply to this repository. At the top sits the **fleet rules file** (`~/.agents/AGENTS.md`), synced across all machines in the `arrrrny` ecosystem from `arrrrny/skills`. Below that sits this repository's local instruction file, `AGENTS.md`, which defines the specific conventions for `zuraffa_auth`. When the two files overlap, the fleet file takes precedence unless the local repository file is **more restrictive**. All changes to fleet-wide behavior happen once in the fleet file rather than being duplicated across repositories.

```mermaid
graph TD
    Fleet["Fleet Rules (~/.agents/AGENTS.md)<br/>synced from arrrrny/skills"] --> Repo["Repo Rules (AGENTS.md)<br/>zuraffa_auth specific"]
    Repo --> Misfire["1. Zuraffa Misfire Rule<br/>Stop → Report → Workaround → Comment"]
    Repo --> Pkg["2. Package-Level Fixes<br/>Fix once in owning package + Depends on:"]
    Repo --> Pool["3. Forklift PR Pool<br/>Review → Apply Fixes → Merge (127.0.0.1:8888)"]
    Repo --> Ops["4. Operational Guards<br/>/tmp clones · Concurrency=2 · Chore issues"]
    Pool -.->|"Locks dependent tasks (`locked`)"| Pkg
    Pool -.->|"Runs on shared host"| Ops
```

The repository's local `AGENTS.md` organizes these rules into clearly delimited blocks, headed by the non-negotiable **Zuraffa Misfire Rule** and followed by the pull request pool contract, the dependency lock specification, the package-level fix mandate, `/tmp` clone isolation, local CI execution, test concurrency limits, and dependency bump tracking.
Sources: [AGENTS.md](AGENTS.md#L1-L37)

## The Zuraffa Misfire Rule: Stop, Report, Work Around, Document
In software engineering, a **misfire** is any unexpected failure encountered while executing a task: a failing test, a compilation error, a runtime crash, or unexpected command output. Because the Zuraffa ecosystem spans multiple interlocking packages (`zuraffa`, `zuraffa_session`, `zuraffa_auth`, and the `zfa` toolchain), an unexpected failure is valuable diagnostic data about the upstream framework or the repository itself. The **Zuraffa Misfire Rule** is hardcoded as the top rule of `AGENTS.md` and forbids skipping a misfire or rationalizing it away.

The rule branches based on where the failure originates: whether the failure comes from the **`zuraffa` framework/toolchain** or from **this repository (`zuraffa_auth`) itself**. In both cases, you must execute a strict four-step protocol immediately upon hitting the first misfire:

| Step | Action | Upstream Zuraffa Misfire (`arrrrny/zuraffa`) | Repository Misfire (`arrrrny/zuraffa_auth`) |
| :--- | :--- | :--- | :--- |
| **1** | **STOP IMMEDIATELY** | Halt on the very first misfire; do not continue past it blindly. | Halt on the very first misfire; do not continue past it blindly. |
| **2** | **Report to GitHub** | Open an issue on `arrrrny/zuraffa` with the failed command, expected vs. actual output, and root cause. | Open an issue on `arrrrny/zuraffa_auth` with full failure details. |
| **3** | **Continue with a Workaround** | Unblock the task using a safe alternative (e.g., skipping the failing check, using an alternative approach, or mocking the failing component). | Unblock the task with a safe workaround so work can proceed. |
| **4** | **Document in Code** | Add a code comment explaining the workaround and linking directly to the `arrrrny/zuraffa` issue. | Add a code comment explaining the workaround and linking to the `zuraffa_auth` issue. |

Sources: [AGENTS.md](AGENTS.md#L19-L37)

### Applying the Misfire Rule in Practice
Beginner developers can see this exact workflow recorded in the repository's specification history. During the baseline setup for `001-auth-port`, dependency resolution initially failed because `zuraffa_session` declared a hosted dependency on `zuraffa: ^6.0.0` while `zuraffa_auth` pointed to a local sibling checkout (`path: ../zuraffa`), making the two version sources impossible to solve together. Following the Misfire Rule, the agent stopped, unified resolution locally via `dependency_overrides` as a workaround, referenced the filed misfire issues in the cycle log, and proceeded to initialize the baseline once `dart pub get` and `dart test` passed. Similarly, when `zfa tdd init` generated `mutation_test: ^1.0.0` and malformed profile bullets, those issues were repaired in baseline task `1.1`–`1.4` and closed out in task `4.4` (*"Misfires filed as GitHub issues; PR opens referencing them"*).

It is also important to distinguish a genuine **misfire** from a **correct toolchain refusal** that provides actionable fix hints. For example, in `006-platform-core`, when `zfa tdd plan --strict-routing` refused trace declarations that pointed to rows in sibling specs (`003`/`004`/`005`) or lacked declared traces altogether, the cycle log explicitly recorded that these were correct contract enforcements with actionable hints—not framework misfires—and resolved them by updating the spec's `traces:` lines.
Sources: [tasks.md](specs/001-auth-port/tasks.md#L8-L22), [cycle-log.md](specs/001-auth-port/tdd/cycle-log.md#L13-L29), [tasks.md](specs/001-auth-port/tasks.md#L44-L50), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L58-L74)

## Fix It Once, at the Package Level
Because the maintainers **own the entire Zuraffa ecosystem**, a defect in a shared package must be fixed **in the package that owns the behavior**, once—not patched around in individual consumer applications. If `zuraffa_auth` (or any underlying dependency like `zuraffa` or `zuraffa_session`) needs a missing capability or has a reproducible bug in a base package, the fix must land at the architectural layer that owns that behavior, and downstream consumers simply consume the release.

This principle is especially critical in `zuraffa_auth` because the repository is structured as a **six-member federated family**. When shared channel decoding, timeout enforcement, or typed-error wrapping logic was needed across the Android, iOS, and macOS adapters, it was implemented once in `packages/zuraffa_auth_platform` (`PlatformAuthEnvelope`) rather than duplicated inside `zuraffa_auth_android`, `zuraffa_auth_ios`, and `zuraffa_auth_macos`. The acceptance criteria for `006-platform-core` (`SC-002`) explicitly verified this by proving that the three native adapter test suites remained **byte-for-byte unchanged** after the shared machinery landed in `zuraffa_auth_platform`.

| Scenario | Anti-Pattern (Consumer Patch) | Mandated Convention (Package-Level Fix) |
| :--- | :--- | :--- |
| **Missing capability in `zuraffa_*`** | Re-implementing helper logic inside an app or adapter package. | Land the capability in the framework package that owns it. |
| **Bug in a base/shared package** | Catching or bypassing the bug in one consumer package. | Fix the root cause in the base package; dependents consume the release. |
| **Fix spanning multiple packages/repos** | Opening simultaneous PRs with no ordering guarantee. | Declare `Depends on: owner/repo#123` so dependents wait (`locked`). |

Sources: [AGENTS.md](AGENTS.md#L117-L133), [spec.md](specs/006-platform-core/spec.md#L96-L114)

### Coordinating Cross-Package Fixes with `Depends on:` and `locked` Status
When a fix spans multiple packages or repositories—for instance, a change in upstream `zuraffa` or `zuraffa_auth` that unblocks work in `zuraffa_auth_firebase`—you coordinate the sequence using the forklift pool's **dependency locking** mechanism. Rather than busy-waiting or polling in a retry loop, the pool models waiting as a first-class task status called **`locked`**. A task enters the `locked` state either at the moment it is minted (if the dependency hold already exists) or during the pool's **30-second dependency sweep**, which stores the hold reason (`dependency lock: …`) on the task row.

You declare a dependency at issue creation time by including a `Depends on:` line in the issue body:
```text
Depends on: arrrrny/zuraffa_auth#42
```
This line (or passing `--depends-on "owner/repo#123"` to `./ingest.sh`, or supplying `dependencies` to `POST /tasks`) ensures the minted task is born `locked`. Structurally, the pool's claim compare-and-swap (CAS) only claims rows in the `queued` state, meaning a `locked` row cannot be claimed by an agent until its prerequisite merges.
Sources: [AGENTS.md](AGENTS.md#L83-L132)

## The Forklift PR Pool: Automated Review, Fixes, and Merge
Every pull request opened in `zuraffa_auth` is owned and processed by the **forklift pool** (`arrrrny/forklift`), a local orchestration pipeline running on the host. You must **never merge or close a pull request manually**, nor should you merge a PR simply because it looks complete. When a PR is opened, the forklift pool mints a strict chain of three tasks in sequence:

```mermaid
flowchart LR
    PR["PR Opened on GitHub"] --> T1["Task 1: PR review &lt;repo&gt;#&lt;n&gt;<br/>(Posts actionable findings)"]
    T1 --> T2["Task 2: Apply review fixes &lt;repo&gt;#&lt;n&gt;<br/>(Pushes 1 fixes round to PR branch)"]
    T2 --> T3["Task 3: Merge PR &lt;repo&gt;#&lt;n&gt;<br/>(Refuses while findings are unaddressed)"]
    T3 --> Done["PR Merged (Task 3 status = done)"]
    Manual["Manual Hand-Merge"] -.->|"Triggers Closed-PR Guard"| Cancel["Task 2 Killed (`cancelled`)<br/>Review Findings Dropped"]
```

### Why Manual Merges Break the Pipeline
If you merge a PR by hand before the forklift pool finishes its review and fixes stages, GitHub closes the pull request prematurely. The pool's dispatcher detects that the PR is closed and kills the pending `Apply review fixes` task with its **closed-PR guard**, logging `…#<n> is closed — cancelled, no agent started`. As a result, every actionable finding posted by the review stage is dropped with no task to apply the fixes. The only sanctioned path from an open PR to a merged PR is waiting for the pool's `Merge PR <repo>#<n>` task to reach `done`.

### Reading the Pool State via the Loopback API
To check the status of your pull request, query the pool's HTTP board on IPv4 loopback (`127.0.0.1:8888`—never `localhost`, which can resolve to IPv6 `::1` on macOS). Each PR stage appears as a row in `/tasks`, which you can filter with `jq`:

```bash
curl -s http://127.0.0.1:8888/tasks \
  | jq -r '.[] | select(.title | test("PR review|Apply review fixes|Merge PR")) \
          | [.title, .status, .id] | @tsv'
```

If the `Apply review fixes` task fails (`failed`) or is `cancelled`, the PR was not properly reviewed and fixed. Inspect the row's `errorMessage`, address the root cause, and requeue the task by relabelling it via `POST /tasks/<id>/label`.
Sources: [AGENTS.md](AGENTS.md#L39-L81)

### Understanding Pool Task Statuses and Transitions
Every task in the forklift pool carries one of seven status values. Understanding this state machine helps you know whether your PR or dependent task is progressing normally, waiting on a dependency, or needs operator intervention:

| Status | Meaning | Can an Agent Claim It? | Required Action |
| :--- | :--- | :--- | :--- |
| `queued` | Ready to be picked up onto an execution lane. | **Yes** (via claim CAS) | Wait for an agent to claim it. |
| `locked` | Blocked by an unmet `Depends on:` prerequisite. | **No** | Wait for the 30s dependency sweep to release it. |
| `running` | Currently being executed by an agent on a lane. | No | Wait for completion. |
| `done` | Completed successfully (`Merge PR` = `done` means merged). | No | None; terminal success state. |
| `failed` | Execution failed with an error (`errorMessage` recorded). | No | Read `errorMessage`, fix cause, relabel to requeue. |
| `needsInput` | Paused awaiting human/operator clarification. | **No** | Operator must provide input. |
| `cancelled` | Terminated (e.g., killed by the closed-PR guard). | No | Inspect why it was cancelled. |
| `paused` | Temporarily suspended by the pool. | **No** | Wait for the pool to resume it. |

Sources: [AGENTS.md](AGENTS.md#L61-L103)

## Supporting Operational Rules: `/tmp` Clones, Concurrency Cap, and Dependency Chores
Three additional conventions in `AGENTS.md` exist specifically to protect the shared host environment and maintain release hygiene while the forklift pool is active.

First, **all work on a PR or issue must happen in an ephemeral `/tmp` clone**, never inside `~/Developer` or inside the `arrrrny/forklift` checkout itself. Cloning into `~/Developer` pollutes your primary workspace with stray checkouts, whereas cloning with a bare repository slug inside an existing checkout nests a repository inside the repo root. The pool's lanes automatically create and tear down clones under `/tmp/<repo>-<pr-or-issue>` (such as `/tmp/fix-pr-<n>` or `/tmp/review-pr-<n>`).
Sources: [AGENTS.md](AGENTS.md#L135-L151)

Second, **test concurrency is strictly capped at `2`** across the fleet. Because the forklift pool and other agents share the same physical host, running an un-capped `flutter test` or `dart test` fan-out can starve host services (a historical incident recorded in `arrrrny/forklift#176` drove system load to 260). Note that `flutter test` completely ignores `dart_test.yaml`; therefore, you must always pass the concurrency flag explicitly (`dart test -j 2` for pure-Dart packages and `flutter test --concurrency=2` for the Flutter Firebase package, matching `.github/workflows/test.yml`) and never raise concurrency on a host running the pool.
Sources: [AGENTS.md](AGENTS.md#L217-L237), [test.yml](.github/workflows/test.yml#L93-L100)

Third, **publishing without filing an upgrade chore issue is incomplete** when held-back upgrades exist. Before cutting a release, you must resolve the lockfile (`rm -f pubspec.lock` and `dart pub get`) and align declared caret constraints in `pubspec.yaml` with the resolved versions. Then, run `dart pub outdated`: any package held back by a constraint or transitive pin (such as `google_fonts` sitting behind a major version bump) must be filed as a GitHub chore issue via the `chore` extension workflow while allowing the publish to continue.
Sources: [AGENTS.md](AGENTS.md#L239-L279), [README.md](.specify/extensions/chore/README.md#L7-L37)

## Quick Reference Checklist for Contributors
Use this checklist whenever you run tests, encounter an error, or prepare a pull request in `zuraffa_auth`:

| Checkpoint | Convention | Command / Artifact |
| :--- | :--- | :--- |
| **On Test/Compile Failure** | Stop immediately; file a GitHub issue on `arrrrny/zuraffa` or `arrrrny/zuraffa_auth`; apply a workaround; link the issue in a code comment. | GitHub Issue + inline `// Workaround: see #<n>` |
| **Where to Fix a Defect** | Fix in the package that owns the behavior (e.g., `zuraffa_auth_platform`), never in a consumer. | Package source + regression test |
| **Cross-Package / Fleet Blocker** | Add `Depends on: owner/repo#123` to the issue body so dependent tasks are born `locked`. | `Depends on: owner/repo#123` |
| **Opening a PR** | Open the PR and let the forklift pool run Review → Apply Fixes → Merge. **Never hand-merge.** | `gh pr create` |
| **Checking PR Status** | Query the IPv4 loopback board and check if `Merge PR <repo>#<n>` is `done`. | `curl -s http://127.0.0.1:8888/tasks \| jq ...` |
| **Running Tests Locally** | Cap concurrency at 2 on the shared host. | `dart test -j 2` / `flutter test --concurrency=2` |
| **Isolated Execution** | Run issue/PR work in `/tmp`, never in `~/Developer`. | `git clone ... /tmp/<repo>-<task>` |

Sources: [AGENTS.md](AGENTS.md#L19-L151), [AGENTS.md](AGENTS.md#L217-L237)

## Where to Go Next
Now that you understand the repository conventions that govern how work is reported, fixed, and merged, continue through the engineering practices section of the catalog:
- To see how local verification runs before a PR is opened, read [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) and [Package Hygiene, Mono-Version Checks, and Publish Dry-Run Gates](5-package-hygiene-mono-version-checks-and-publish-dry-run-gates).
- To understand the package boundaries where package-level fixes land, review [Choosing a Package: The Federated Family and Platform Support Matrix](3-choosing-a-package-the-federated-family-and-platform-support-matrix).
- To see how specifications and task lists feed into the implementation and PR workflow, read [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar) and [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).
- For the final release mechanics that follow a merged PR, continue to [Release Pipeline: Mono-Version Bump, CHANGELOG Propagation, and Publish Order](26-release-pipeline-mono-version-bump-changelog-propagation-and-publish-order).