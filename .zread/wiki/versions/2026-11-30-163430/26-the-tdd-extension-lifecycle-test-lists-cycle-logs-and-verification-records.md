Spec-driven development produces a good specification and then hands it to an agent that writes code and tests in the same breath. That is where the guarantee leaks: tests written alongside the code they check tend to pass while proving very little, and a green suite reads as *done*. The `tdd` extension installed in this repository closes that gap with **artifacts rather than trust** — a per-feature test list that is the plan, an append-only cycle log that is the evidence, and a verification record that is the audit. This page documents how those three records are produced, what each field means, how the `zfa` engine delegates the loop deterministically, and where the repository's actual artifacts deviate from the shipped templates.

Sources: [README.md](.specify/extensions/tdd/README.md#L1-L13), [extension.yml](.specify/extensions/tdd/extension.yml#L1-L18)

## The Artifact Contract: Three Records, Three Mutability Rules

Two ideas carry the whole design, and they are stated explicitly in the loop playbook: **the test list is the plan**, and **a test only counts if it can fail**. Everything else in the lifecycle is machinery that makes those two claims auditable. The records are deliberately separated by mutability, because a file that is both the plan and the evidence can be quietly rewritten to match whatever the code turned out to do.

| Artifact | Written by | Mutability | Audited by | Answers |
| --- | --- | --- | --- | --- |
| `tdd/test-list.md` | `speckit.tdd.plan` | Rewritten as the plan evolves | `verify` (trace resolution) | What must be true, and which criterion each behavior serves |
| `tdd/cycle-log.md` | `speckit.tdd.run` | **Append only** — never edit a past entry | `verify` (red evidence) | What actually failed, and what made it pass |
| `tdd/verification.md` | `speckit.tdd.verify` | Written once per audit pass | Read by the reviewer | Whether the discipline held and the tests bite |

The template states the separation as a compact aphorism that is worth internalizing: *a list without a log is a wish, and a log without a list is a diary.* A correction to a past cycle is not an edit — it is a new entry that says what it corrects.

Sources: [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L1-L10), [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L161-L171)

All three live inside the feature directory spec-kit already resolved, alongside the core documents. The extension also records two machine-readable side artifacts in this repository — `tdd/mutant-run.md` (the deliberate-mutant matrix) and `tdd/traceability.md` (the criteria-to-behavior coverage proof with a spec hash) — plus an (empty, in every feature here) `tdd/ui-ledger.md` for widget surfaces.

Sources: [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L12-L25), [traceability.md](specs/003-android-auth-adapter/tdd/traceability.md#L1-L11)

## The Lifecycle: Four Commands, Three Hooks, One Hard Gate

The extension contributes four slash commands and binds three of them to spec-kit lifecycle hooks. The decisive design choice is that `before_implement` is **not optional**: spec-kit only waits for a hook whose `optional` flag is false, and an optional pre-hook would print its offer while `/speckit.implement` wrote the whole feature in the same run — the exact failure the hook exists to prevent.

```mermaid
flowchart TD
    A["/speckit.tdd.setup<br/>once per repository"] --> P[".specify/memory/tdd-profile.md<br/>(proven commands)"]
    S["/speckit.specify … /speckit.tasks"] --> B
    P --> B["after_tasks hook<br/>speckit.tdd.plan (optional)"]
    B --> L["tdd/test-list.md<br/>+ tasks.md reordered"]
    L --> C["before_implement hook<br/>speckit.tdd.run (NOT optional)"]
    C --> R["tdd/cycle-log.md<br/>red → green → refactor"]
    R --> I["/speckit.implement<br/>only non-behavior work remains"]
    I --> D["after_implement hook<br/>speckit.tdd.verify (optional)"]
    D --> V["tdd/verification.md<br/>verdict + remediation"]
    V -.->|"FAIL: remediation tasks"| C
```

The hook wiring is registered centrally, so the whole fleet of packages inherits the same gate without each package re-declaring it. Note that `gym` occupies the same `before_implement` slot with `optional: true` and `priority: 10` — the TDD entry is the one that blocks.

Sources: [extension.yml](.specify/extensions/tdd/extension.yml#L20-L54), [extensions.yml](.specify/extensions.yml#L9-L31), [README.md](.specify/extensions/tdd/README.md#L54-L59)

### Setup: the profile is a proof, not a guess

`/speckit.tdd.setup` exists because *a wrong profile is worse than a missing one* — a single-test command that silently runs nothing turns every red into a false green. The command therefore runs each candidate command once and records only observed behavior. In zuraffa-wired projects it records **`zfa` as the engine**, with raw `dart`/`flutter` commands appearing only as what `zfa` itself invokes underneath.

The committed profile for this repository is Dart-shaped and machine-readable: `dart test {file} --plain-name "{name}"` for a single test, `dart test` for the suite, `dart test --coverage` for coverage, with `mutation_test` opt-in as a dev dependency. Phase 4 of setup proposes a constitution principle and applies it only with approval, since the constitution is the user's document.

Sources: [speckit.tdd.setup.md](.specify/extensions/tdd/commands/speckit.tdd.setup.md#L21-L48), [speckit.tdd.setup.md](.specify/extensions/tdd/commands/speckit.tdd.setup.md#L50-L87), [tdd-profile.md](.specify/memory/tdd-profile.md#L1-L30)

### Plan, run, verify: deterministic dispatch with an LLM fallback

Each of the three remaining commands opens with the same engine probe — `zfa --version` plus the existence of `.zfa.json` — and splits into a deterministic branch and a fallback branch. The contract is asymmetric and explicit: **never use the fallback when zfa is available**, because deterministic derivation is the contract and its evidence is the only kind `verify` accepts without penalty.

| Command | Deterministic dispatch | LLM's residual role | Writes |
| --- | --- | --- | --- |
| `speckit.tdd.plan` | `zfa tdd plan "$FEATURE_SLUG"` | Sync `tasks.md` ordering + mandatory test tasks; report counts | `tdd/test-list.md`, `tdd/cycle-log.md` baseline, `tasks.md` |
| `speckit.tdd.run` | `zfa tdd run "$FEATURE_SLUG" --timeout 25` | Fix honest stops (compile errors, minimal green), then **re-dispatch** | tests, source, `tdd/cycle-log.md`, ticked tasks |
| `speckit.tdd.verify` | `zfa tdd verify --feature "$FEATURE_SLUG"` | Interpret the verdict, drive remediation | `tdd/verification.md`, remediation in `tasks.md` |

The `--timeout 25` in the run command is not arbitrary: 25 minutes per step is recorded as the measured safe ceiling on an Intel Mac. The LLM's role in the loop narrows to two things — writing the smallest change that satisfies a certified-red test, and repairing generator defects — and after any fix it must re-dispatch rather than continue by hand past a gate.

Sources: [speckit.tdd.plan.md](.specify/extensions/tdd/commands/speckit.tdd.plan.md#L17-L53), [speckit.tdd.run.md](.specify/extensions/tdd/commands/speckit.tdd.run.md#L20-L42), [speckit.tdd.run.md](.specify/extensions/tdd/commands/speckit.tdd.run.md#L84-L93), [speckit.tdd.verify.md](.specify/extensions/tdd/commands/speckit.tdd.verify.md#L18-L35)

### The exit-code contract

Every dispatch is interpreted through a small, closed exit-code vocabulary. This is what makes the loop *deterministic* rather than merely scripted: the meaning of a failure is fixed before the run starts, so a runner error cannot be mistaken for a spec defect or vice versa.

| Exit | Meaning | Required action |
| --- | --- | --- |
| `0` | Plan written / gate passed | Read the emitted list, report counts, sync `tasks.md` |
| `1` | Derivation stopped honestly (gap found) or mutation survived | Report the gap verbatim; do **not** paper over it |
| `2` | Grammar/parse error in the spec | Report the offending line; suggest a spec fix |
| `3` | Template version drift (or spec edited after plan) | Report the fix line; re-plan required |
| other | Runner error | Report verbatim; do not retry blindly |

Exit 2 and 3 are explicitly *not* loop problems — they are spec or template problems, and the correct response is to report them with the fix line rather than to improvise around them.

Sources: [speckit.tdd.plan.md](.specify/extensions/tdd/commands/speckit.tdd.plan.md#L45-L53), [speckit.tdd.run.md](.specify/extensions/tdd/commands/speckit.tdd.run.md#L73-L76), [traceability.md](specs/003-android-auth-adapter/tdd/traceability.md#L3-L3)

## The Test List: Frontmatter, Ids, States, Traces

The test list opens with a YAML block that is the feature's TDD status record: the feature slug, the loop direction, the profile path, the criterion count, the short SHA the list was derived from, and the suite baseline at planning time. `loop: outside-in` is the default; `inside-out` is for work with no user-visible surface of its own — a pure library, an internal algorithm — where there is no outer loop to open.

```mermaid
stateDiagram-v2
    [*] --> PENDING
    PENDING --> RED: test written, failing for the right reason
    RED --> GREEN: smallest change; suite green
    GREEN --> DONE: refactor done or judged unnecessary
    PENDING --> BASELINE: characterization test, green on untouched code
    PENDING --> BLOCKED: one-line reason recorded
    PENDING --> DROPPED: out of scope, reason kept in the table
    RED --> RED: unfinished cycle at session end (reported)
    DONE --> [*]
```

Behavior ids are **stable and never reused or renumbered**, because the cycle log references them: `A1, A2…` for outer-loop acceptance behaviors (one per acceptance criterion), `U1, U2…` for inner-loop unit behaviors, and `contract:A1…` for declared layer-contract methods. Behaviors discovered mid-loop keep appending at the end of their series, so a gap in the numbering is normal once something is dropped. `RED` is a working state, not a resting one — a list left with a `RED` behavior at session end is reported as an unfinished cycle.

Sources: [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L42-L95), [test-list.md](specs/001-auth-port/tdd/test-list.md#L1-L9)

The `traces` column is the load-bearing one: every line must resolve to a real acceptance criterion, functional requirement, or recorded invariant id in `spec.md`, and trace values are checked mechanically by the audit. A `traces` value pointing at a test that does not exist is a `HIGH` finding, because the list is then lying about coverage. Two shapes of list coexist in this repository, and the difference is diagnostic of which engine generation produced them.

| Aspect | Upstream template shape | zfa-derived shape (003–006) |
| --- | --- | --- |
| Columns | `id \| behavior \| traces \| kind \| state \| test` | `id \| behavior \| traces \| state` |
| Extra lanes | — | widget behaviors, contract loop, key entities, layer contracts, routing provenance |
| `kind` cell | `example`, `property`, `contract`, `approval`, `characterization` | finder-kind taxonomy (presence, absence, route-outcome, enabled-state, sequence) |
| Provenance | `planned_at` SHA | per-behavior `route:` lines naming the declared marker or the refused legacy fallback |

Sources: [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L97-L133), [test-list.md](specs/001-auth-port/tdd/test-list.md#L36-L45), [test-list.md](specs/006-platform-core/tdd/test-list.md#L18-L48), [test-list.md](specs/006-platform-core/tdd/test-list.md#L64-L77)

The routing-provenance block is worth reading closely, because it records refusals rather than hiding them: in `006-platform-core`, `U5` and `U6` are marked `refused [danglingReference: …]` because they traced to contract rows declared in *sibling* specs rather than in their own. That is a correct refusal under strict routing, and the cycle log records the resolution rather than deleting the rows.

Sources: [test-list.md](specs/006-platform-core/tdd/test-list.md#L71-L77), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L58-L74)

## The Cycle Log: Append-Only Evidence and the Three Species of Red

Each cycle entry records the four facts the audit cannot reconstruct afterwards: the command that produced the red, the failure output, what made it green, and what the refactor step changed — plus the commit. The log opens with a `## Baseline` block (suite command, observed counts, dependency state, the plan gate's exit code) and closes with `## Notes and deviations` for anything that does not fit a cycle.

The most instructive part of the discipline is that **not every red looks the same**, and the log must say which kind it observed. Three species appear across this repository's features.

| Red species | When it occurs | What the log records | Example |
| --- | --- | --- | --- |
| **Natural (phase-0)** | Greenfield package: suite written first against compiling stubs | N tests failing with `UnimplementedError` before any implementation existed | `006`: 10 failed, 1 non-subject pass |
| **Deliberate mutant** | Brownfield: the behavior already exists, so no honest no-implementation red is possible | The injected mutant, the observed failure, the byte-for-byte revert | `001`: 18/18 injections killed |
| **Compile-error classification** | The generated test does not compile | `classification=compile-error`; fix escaping/imports **without touching assertions**, then resume | handled by `speckit.tdd.run` |

A test that passes on first run is not evidence, and the prescribed response is the deliberate-mutant check: break the implementation in the smallest way that should violate the behavior, confirm the test now fails, then restore the code exactly. If the test still passes with the mutant in place, the test is worthless and must be rewritten.

Sources: [tdd-test-list-template.md](.specify/extensions/tdd/templates/tdd-test-list-template.md#L171-L224), [tdd-loop-playbook.md](.specify/extensions/tdd/templates/tdd-loop-playbook.md#L94-L126), [speckit.tdd.run.md](.specify/extensions/tdd/commands/speckit.tdd.run.md#L53-L66), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L15-L22), [cycle-log.md](specs/001-auth-port/tdd/cycle-log.md#L31-L39)

Two entries in this repository demonstrate the honesty the format is designed to force. In `003`, a mutant injected at the sign-in call-site **survived** — because `_invoke` merges the context arguments itself, so the mutant removed a duplication rather than the feature; the log records the survival and the re-injection at the real seam instead of quietly dropping it. In `006`, Cycle 6 records that a `--strict-routing` claim in an earlier entry *had never actually been run*, and says so rather than papering over it.

Sources: [cycle-log.md](specs/003-android-auth-adapter/tdd/cycle-log.md#L47-L55), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L58-L74)

## The Verification Record: Grading From Cold Context

`verify` is the only stage that reads all three records plus git history, and it grades **from cold context** — reading the tests as written, not as intended, and re-reading every file rather than trusting the session that authored them. The rubric answers five questions in order, because a failure in an earlier question makes the later ones less meaningful: did the tests come first, do they assert behavior, would they catch a bug, is every requirement covered, and are the tests worth keeping.

```mermaid
flowchart LR
    CL["tdd/cycle-log.md<br/>self-reported"] --> V{Verdict}
    GH["git history<br/>actual change order"] --> V
    TF["test + source files<br/>what asserts today"] --> V
    V --> P["PASS"]
    V --> PWG["PASS_WITH_GAPS"]
    V --> F["FAIL → remediation tasks"]
    V --> B["BLOCKED"]
```

Three independent evidence sources feed the verdict, and **agreement between them is what makes it trustworthy; disagreement is itself a finding**. When the cycle log claims a red that history contradicts, history wins and the discrepancy is reported; when history is squashed and cannot show ordering, the report says so rather than inferring compliance.

Sources: [tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L9-L44)

Per behavior, the evidence is classified into exactly one bucket, and the counts are what the verification record's frontmatter carries.

| Class | Criteria |
| --- | --- |
| `PROVEN` | Cycle log records the red command and output, **and** git history shows the test changing in the same commit as, or before, the source |
| `LIKELY` | Cycle log records a red, but history cannot corroborate the order (squashed or amended commits) |
| `TEST_AFTER` | No red recorded, or history shows the source landing before its test |
| `NO_TEST` | The behavior has no test at all |
| `NOT_APPLICABLE` | Characterization baseline, green by definition against untouched code |

Sources: [tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L46-L56)

The verdict **fails closed**: when evidence is missing, the result is not "pass by default". `FAIL` is triggered by any `HIGH` smell, any `TEST_AFTER` or `NO_TEST` behavior, any weakened or skipped existing test, any acceptance criterion without a test, or any surviving mutant inside a behavior marked `DONE`. On `FAIL`, remediation tasks are appended to `tasks.md` (one per finding), driven back through `/speckit.tdd.run` as new behaviors, and the audit is re-run — with a hard cap of three remediation passes.

Sources: [tdd-test-quality-rubric.md](.specify/extensions/tdd/templates/tdd-test-quality-rubric.md#L189-L199), [speckit.tdd.verify.md](.specify/extensions/tdd/commands/speckit.tdd.verify.md#L37-L67)

A real record shows the shape. `006-platform-core` closes with `verdict: PASS`, `behaviors: 10 / proven: 10`, `high_smells: 0`, `criteria_covered: 6`, `mutants_survived: 0`, and a `toolchain_gates` line quoting both the plain plan and the strict-routing re-run. The `real_device` field is the repository's own addition to the format, and it is answered rather than left blank: *not applicable — pure-Dart envelope machinery over an injected seam; no platform channel is involved.*

Sources: [verification.md](specs/006-platform-core/tdd/verification.md#L1-L20), [verification.md](specs/005-macos-auth-adapter/tdd/verification.md#L1-L20)

## Worked Example: Two Roads to an Honest Red

The same lifecycle produced two structurally different features, and comparing them is the fastest way to understand the design.

| Dimension | `001-auth-port` (brownfield) | `006-platform-core` (greenfield) |
| --- | --- | --- |
| Loop direction | `inside-out` — the public API is the test surface | `outside-in` — acceptance behaviors ride four package suites |
| Behaviors | 18 (all unit; no outer loop) | 10 (3 acceptance, 6 unit, 1 contract) |
| Red species | Deliberate mutant, 18 injections | Natural phase-0, 10 `UnimplementedError` failures |
| Mutation evidence | `mutant-run.md`, 18/18 KILLED, 0 SURVIVED | `mutant-run.md`, 2/2 KILLED |
| Decisive acceptance | Additive suite, shipped 11 tests untouched | Adapter test files **byte-for-byte unchanged** |
| Verdict | PASS (18/18 proven, 8/8 FRs) | PASS (10/10 proven, 6/6 criteria) |

The `001` case is the more subtle one: the service shipped already implemented, so no cycle could produce an honest no-implementation red. Each behavior's red was therefore established by injecting a mutant into the subject, observing the targeted test fail through the profile's single command, and reverting with byte-for-byte verification. The verification record is explicit that this is a deliberate protocol with a tooling caveat, not a silent substitution — the `mutation_test` pin was raised from the init-generated `^1.0.0` to `^1.8.0` so a future `zfa tdd verify` run composes with the toolchain's report parser.

Sources: [test-list.md](specs/001-auth-port/tdd/test-list.md#L1-L31), [mutant-run.md](specs/001-auth-port/tdd/mutant-run.md#L1-L29), [verification.md](specs/001-auth-port/tdd/verification.md#L31-L44), [verification.md](specs/001-auth-port/tdd/verification.md#L88-L96), [cycle-log.md](specs/006-platform-core/tdd/cycle-log.md#L24-L44), [mutant-run.md](specs/006-platform-core/tdd/mutant-run.md#L1-L15)

## Observed Deviations in This Repository

Documenting the gaps is part of the discipline — the rubric's own rule is that a forbidden shortcut encountered in existing work is *reported, not silently corrected*. Four deviations are verifiable from the tree as it stands.

| Deviation | Evidence | Consequence |
| --- | --- | --- |
| `007` has only a verification record | `specs/007-firebase-auth-provider/tdd/` contains `verification.md` alone | No test list and no cycle log ⇒ the audit's first evidence source is missing; the record is hand-written with no frontmatter verdict block |
| `007` tasks are unchecked while the record claims green | 0 `[x]`, 8 `[ ]` in `tasks.md` | The tick-the-task bookkeeping step did not run; the record and the task file disagree |
| No `[behavior: <id>]` markers in any `tasks.md` | `grep -rn "\[behavior:" specs/` returns nothing | This repository uses `**[TEST]**` prefixes and phase grouping instead; the plan command's Step 3 convention is not in force |
| Engine detection resolves to `ZFA_MISSING` on a fresh clone | `.zfa.json` is gitignored; `zfa --version` is not on a clean checkout | All four commands take the LLM-guided fallback branch, whose evidence `verify` accepts only with penalty |

The first two are the same feature and are worth reading together: `007`'s verification record reports honest reds with quoted runner output (`00:00 +0 -1: Some tests failed.`) and a full coverage-to-FR map, but it is a *narrative* record rather than the frontmatter-bearing artifact the rubric specifies, and the task file was never ticked.

Sources: [verification.md](specs/007-firebase-auth-provider/tdd/verification.md#L1-L23), [tasks.md](specs/007-firebase-auth-provider/tasks.md#L6-L16), [speckit.tdd.plan.md](.specify/extensions/tdd/commands/speckit.tdd.plan.md#L55-L66), [speckit.tdd.run.md](.specify/extensions/tdd/commands/speckit.tdd.run.md#L92-L93), [.gitignore](.gitignore#L7-L8)

A fifth, subtler deviation is architectural rather than procedural: the installed extension is **upstream `1.1.2` with locally rewritten command bodies**. The manifest still describes LLM-driven derivation, while every command file now opens with a `zfa` probe and delegates. The registry confirms the provenance as `source: local`, so the manifest descriptions are stale relative to the behavior — a reader who trusts `extension.yml` over the command files will draw the wrong conclusion about determinism.

Sources: [extension.yml](.specify/extensions/tdd/extension.yml#L20-L34), [speckit.tdd.plan.md](.specify/extensions/tdd/commands/speckit.tdd.plan.md#L1-L9), [.registry](.specify/extensions/.registry#L1-L12)

## Reading Order and Next Steps

The lifecycle only makes sense once the grammar it consumes is understood, because `plan` refuses specs whose traces dangle and `verify` re-checks the spec hash. Read the specification layer first, then the loop, then the quality machinery that this page has only summarized.

1. [Spec Layout and the zuraffa-1.0 Document Grammar](24-spec-layout-and-the-zuraffa-1-0-document-grammar) — the `Template Version` pin, `Type` markers, `traces:` lines and Layer Contracts rows that the test list's `traces` column resolves against.
2. [The Spec-Grammar Conformance Guard and the Semantic Freeze](25-the-spec-grammar-conformance-guard-and-the-semantic-freeze) — the guard whose own behaviors (`U1..U9`, `contract:A1..A2`) were driven through this exact loop in `002-spec-grammar-refit`.
3. [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing) — the double-selection rules and the `mutation_test` tooling that the `mutant-run.md` matrices are the manual precursor to.
4. [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh) — the suite command that the profile's `full_suite` key ultimately stands in for.
5. [Repository Conventions: Misfire Rule, Package-Level Fixes, and the PR Pool](29-repository-conventions-misfire-rule-package-level-fixes-and-the-pr-pool) — the conventions a verification record's `real_device` and remediation notes are written against.