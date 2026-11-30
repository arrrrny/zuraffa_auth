Every behavior in this repository is specified before it is written, and every specification is written in a single, machine-checkable dialect called **`zuraffa-1.0`**. This page explains the two directory roots that hold that discipline — `specs/` for the documents and `.specify/` for the tooling — and then dissects the grammar itself: the exact section anatomy, markers, and continuation lines that a conformant spec must carry so the `zfa tdd plan` engine can derive a test list deterministically. The companion guard that keeps the grammar honest over time is covered separately in [Spec-Grammar Conformance Guard and Semantic Freeze](24-spec-grammar-conformance-guard-and-semantic-freeze); here the focus is the layout and the grammar's shape.

Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L1-L11), [research.md](specs/002-spec-grammar-refit/research.md#L1-L16)

## The Two Roots: `specs/` and `.specify/`

The repository carries its spec-driven discipline in two sibling roots that never overlap in responsibility. **`specs/`** is the human-facing document tree: one numbered directory per feature, each holding the specification, the plan, the task breakdown, and the derived TDD evidence. **`.specify/`** is the machine-facing configuration tree: the installed spec-kit extensions, their hook wiring, and the memory profile that tells the tooling which language and test runner to drive. The number prefix (`001`…`007`) is the ordering contract — it fixes the sequence in which features were specified and gives every artifact a stable, sortable identity.

```mermaid
graph TD
    A["Repository root"] --> B["specs/"]
    A --> C[".specify/"]
    A --> D["packages/"]

    B --> B1["001-auth-port/"]
    B --> B2["002-spec-grammar-refit/"]
    B --> B3["003…007 feature dirs"]
    B1 --> B1a["spec.md · plan.md · tasks.md"]
    B1 --> B1b["tdd/ evidence"]

    C --> C1["extensions/ (bug, chore, git, gym, spec-stats, tdd, gh-triage)"]
    C --> C2["extensions.yml (hook wiring)"]
    C --> C3["memory/tdd-profile.md"]

    D --> D1["zuraffa_auth + platform/federated packages"]
```

The `.specify/extensions/.registry` pins each installed extension to a version and an integrity hash, and `.specify/extensions.yml` declares which commands fire at each lifecycle phase. The `tdd` extension (v1.1.2) is the one that actually consumes the grammar; the others (`git`, `gym`, `spec-stats`, `bug`, `chore`, `gh-triage`) handle branching, gating, dashboards, and issue flow around it.

Sources: [extensions.yml](.specify/extensions.yml#L1-L57), [.registry](.specify/extensions/.registry#L1-L75), [tdd extension.yml](.specify/extensions/tdd/extension.yml#L1-L18)

## Anatomy of a Feature Directory

A feature directory is not a flat folder of prose — it is a pipeline of artifacts, each derived from the one before it. The **specification** states *what* and *why*; the **plan** states *how* (stack, structure, risks); the **tasks** break the plan into ordered, checkboxed work; and the **`tdd/` subdirectory** holds the test-first evidence the loop produces. The table below maps each artifact to its role and the grammar or tool that governs it.

| Artifact | Role | Governed by |
| -- | -- | -- |
| `spec.md` | Normative behavior in `zuraffa-1.0` grammar | Template pin + `zfa tdd plan` gates |
| `plan.md` | Technical context, constitution checks, project structure, risks | Constitution + plan conventions |
| `tasks.md` | Ordered `[TEST]`/`[behavior:]` tasks, test-before-implementation | `speckit.tdd.plan` reordering |
| `tdd/test-list.md` | Derived behaviors (outer acceptance, inner unit) | `zfa tdd plan` output |
| `tdd/cycle-log.md` | Red/green evidence per behavior | `speckit.tdd.run` |
| `tdd/verification.md` | Test-first audit, mutation results, coverage verdict | `speckit.tdd.verify` |
| `contracts/*.md` | Declared function/domain contracts (when present) | Spec's Layer Contracts |

The `002-spec-grammar-refit` feature is the clearest illustration because its *subject under test is a spec file itself*: its plan declares that the "implementation" of the feature is the rewritten `specs/001-auth-port/spec.md`, and its project structure shows the `contracts/`, `tdd/`, and `test/` split explicitly. Newer features (`003` onward) carry `plan.md`, `spec.md`, `tasks.md`, and a `tdd/` evidence set; `007-firebase-auth-provider` is still early and carries only `spec.md`, `tasks.md`, and a `tdd/verification.md`.

Sources: [plan.md](specs/002-spec-grammar-refit/plan.md#L28-L44), [tasks.md](specs/002-spec-grammar-refit/tasks.md#L1-L7)

## The zuraffa-1.0 Grammar: Anatomy of a Conformant Spec

The grammar is a fixed sequence of sections, each with a mandatory marker or table shape. A conformant spec is not merely well-written — it is *parseable*: the `zfa` engine's `SpecParser` recognizes exactly one template version (`zuraffa-1.0`, from zuraffa 6.2.2) and refuses anything else as contract drift before parsing a single requirement. The diagram below shows the section order and the marker each section contributes to the parse.

```mermaid
graph LR
    H["Metadata header<br/>**Template Version**: zuraffa-1.0"] --> US["## User Scenarios & Testing<br/>### User Story n (Priority: Pn)<br/>**Type**: marker per scenario"]
    US --> FR["## Requirements<br/>### Functional Requirements<br/>FR-nnn + traces: line"]
    FR --> LC["## Layer Contracts<br/>**Function** / **Domain**<br/>name(Params) -> Return"]
    LC --> KE["### Key Entities<br/>3-column table"]
    KE --> SC["## Success Criteria<br/>SC-nnn"]
    SC --> AS["## Assumptions<br/>v1 boundaries"]
```

The sections are order-sensitive in practice because the parser and the conformance guard both scan top-to-bottom, and the `## Layer Contracts` / `### Key Entities` rows are what `traces:` names must resolve against. The next subsections walk the grammar element by element.

Sources: [spec.md](specs/001-auth-port/spec.md#L1-L16), [research.md](specs/002-spec-grammar-refit/research.md#L17-L30)

### The Metadata Header and the Template Pin

The first non-blank content of a conformant spec is the pin: `**Template Version**: `zuraffa-1.0``. The marker is case-insensitive and the backticks are optional, but the *value* must equal the single known version exactly — anything else (or nothing) is contract drift, and `zfa tdd plan` exits `3` before parsing. The header also carries the feature branch, creation date, status, and input, but only the pin is grammatically load-bearing. The `002` research note captured the real pre-refit failure verbatim: `contract drift — missing **Template Version** marker`, exit 3, no test list written.

Sources: [spec.md](specs/001-auth-port/spec.md#L1-L14), [research.md](specs/002-spec-grammar-refit/research.md#L3-L16), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L102-L105)

### User Scenarios with `**Type**` Routing

Behavior is expressed as prioritized, independently testable user stories, each headed `### User Story n - <title> (Priority: Pn)`. Under each story, numbered **Given/When/Then** acceptance scenarios must each carry a `**Type**:` continuation line on the line after the scenario header. The routing kinds the grammar accepts are a closed set — `acceptance`, `widget`, `unit`, `theme`, `ffi`, `platform` — and a marker outside that set, a duplicate marker, or a scenario with no marker at all is a named violation. The `--strict-routing` gate additionally requires that every FR `traces:` name resolves, which is why the `**Type**` marker and the trace line are the two load-bearing declarations of the scenarios-and-requirements half of the grammar.

Sources: [spec.md](specs/001-auth-port/spec.md#L16-L82), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L45-L48), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L183-L246)

### Functional Requirements and the `traces:` Continuation

Each requirement is a `- **FR-nnn**:` bullet written in MUST-language. When an FR exercises a service seam — it mentions a name like `AuthService`, `AuthProvider`, `SessionPort`, the composition root, or one of the three entities — it must carry an indented `traces:` continuation line naming declared contract rows. A trace token may qualify a row's method (`Row.method`); the *row* part is what must resolve, mirroring the toolchain's disambiguation rule for multi-method contract rows. A trace naming a row that no Layer Contracts bullet or Key Entities row declares is a dangling reference and fails the strict gate.

Sources: [spec.md](specs/001-auth-port/spec.md#L96-L148), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L50-L59), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L380-L438)

### Layer Contracts and Key Entities

The `## Layer Contracts` section declares the service surface as bold layer labels (`**Function**:`, `**Domain**:`) followed by bullets of the form `` - `Name`: `signature`, `signature` ``, where every signature matches `name(Params) -> Return`. A conformant service spec must declare `AuthService`, `AuthProvider`, `SessionPort`, and the composition root (`registerAuthDependencies`). The `### Key Entities` subsection is a strict 3-column table — `| Entity | Fields | Purpose |` — and must contain `AuthToken`, `AuthIdentity`, and `AuthSession`. These two sections together form the *declaration universe* against which every `traces:` token resolves.

Sources: [spec.md](specs/001-auth-port/spec.md#L150-L166), [data-model.md](specs/002-spec-grammar-refit/data-model.md#L24-L31), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L61-L74)

### Success Criteria and Assumptions

The grammar closes with two mandatory sections. `## Success Criteria` carries measurable `**SC-nnn**` outcomes, and `## Assumptions` carries the boundary bullets. The v1 out-of-scope prose of the original spec is deliberately relocated into `## Assumptions` because `## Out of scope` is *not* a `zuraffa-1.0` template section — a fact the `002` spec states explicitly. The section scanner is depth-aware: a deeper `### Measurable Outcomes` heading stays inside `## Success Criteria` rather than closing it, so nested subheadings do not accidentally empty the section.

Sources: [spec.md](specs/001-auth-port/spec.md#L168-L190), [spec.md](specs/002-spec-grammar-refit/spec.md#L115-L120), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L325-L378)

## The Extension Pipeline That Consumes the Grammar

The grammar is not inert — a chain of spec-kit hooks drives a spec from document to verified implementation. `.specify/extensions.yml` wires commands to lifecycle phases: `before_specify` creates the feature branch, `after_tasks` derives the test list, `before_implement` runs the red-green-refactor loop, and `after_implement` audits TDD discipline. The `tdd` extension's `before_implement` hook is deliberately **not optional** — spec-kit only waits for a hook whose `optional` flag is `false`, which is the exact mechanism that prevents `/speckit.implement` from writing a whole feature in one pass without a recorded red phase first.

```mermaid
graph TD
    S["before_specify<br/>git.feature"] --> SP["specify → spec.md"]
    SP --> T["after_tasks<br/>tdd.plan (derive test-list)"]
    T --> I["before_implement<br/>tdd.run (RED→GREEN loop, optional:false)"]
    I --> V["after_implement<br/>tdd.verify (audit)"]
    V --> C["git.commit hooks around each phase"]
```

The `speckit.tdd.plan` command itself is a thin dispatcher: it detects whether `zfa` is available (`.zfa.json` present), and if so delegates derivation to `zfa tdd plan` — the LLM never re-derives what the deterministic engine already derives. Its exit-code table is the grammar's runtime contract: `0` plan written, `1` honest gap, `2` grammar/parse error, `3` template version drift. That table is the operational face of the grammar described above.

Sources: [extensions.yml](.specify/extensions.yml#L11-L75), [tdd extension.yml](.specify/extensions/tdd/extension.yml#L35-L54), [speckit.tdd.plan.md](.specify/extensions/tdd/commands/speckit.tdd.plan.md#L17-L53)

## Where to Go Next

The grammar on this page is the *contract*; the guard that enforces it on every `dart test` run is the *enforcement*. Read [Spec-Grammar Conformance Guard and Semantic Freeze](24-spec-grammar-conformance-guard-and-semantic-freeze) to see how `SpecConformance.check` turns each grammar element into a named violation and how the semantic-freeze topic list prevents a grammar refit from silently redefining behavior. To understand how the derived test list becomes executable evidence, continue to [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing). For the repository-wide conventions that surround this layout — the misfire rule, package-level fixes, and the PR pool — see [Repository Conventions: Misfire Rule, Package-Level Fixes, and PR Pool](27-repository-conventions-misfire-rule-package-level-fixes-and-pr-pool).