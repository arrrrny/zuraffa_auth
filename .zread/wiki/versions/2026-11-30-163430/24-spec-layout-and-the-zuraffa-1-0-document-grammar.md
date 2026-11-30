Every behavior in this repository is specified before it is written, and every specification is written in one machine-checkable dialect called **`zuraffa-1.0`**. This page documents the two directory roots that hold that discipline and then dissects the grammar itself: the section sequence, the markers, and the continuation lines that make a spec *parseable* rather than merely well-written. The companion auditor that keeps the grammar honest over time is documented separately in [The Spec-Grammar Conformance Guard and the Semantic Freeze](25-the-spec-grammar-conformance-guard-and-the-semantic-freeze); here the concern is layout and shape.

## Two Roots: `specs/` Holds Documents, `.specify/` Holds Tooling

The repository separates *what is specified* from *what specifies it*. `specs/` is a flat sequence of numbered feature directories — `001-auth-port` through `007-firebase-auth-provider` — each self-contained. `.specify/` carries the extensions and the machine-readable profile that the `zfa` toolchain reads. Neither root is decorative: the documents are inputs to a parser, and the tooling is the parser's configuration.

```mermaid
flowchart LR
    S["specs/NNN-slug/spec.md<br/>zuraffa-1.0 grammar"] -->|after_tasks hook| P["specs/NNN-slug/tdd/test-list.md"]
    P -->|before_implement hook| R["tdd/cycle-log.md<br/>red → green evidence"]
    R -->|after_implement hook| V["tdd/verification.md<br/>audit + mutation results"]
    S -.->|spec-hash| T["tdd/traceability.md<br/>FR/AC → behavior rows"]
    X[".specify/extensions.yml<br/>hook wiring"] -.-> P
    X -.-> R
    X -.-> V
    M[".specify/memory/tdd-profile.md<br/>dart test commands"] -.-> R
```

The wiring is declarative. `.specify/extensions.yml` installs seven extensions and binds the `tdd` extension to three lifecycle points: `after_tasks` derives the test list from `spec.md` and `plan.md`, `before_implement` runs the red-green-refactor loop over that list, and `after_implement` writes the verification record. The Dart profile supplies the concrete commands (`dart test`, `dart test {file} --plain-name "{name}"`) that the loop executes.
Sources: [extensions.yml](.specify/extensions.yml#L1-L11), [extensions.yml](.specify/extensions.yml#L40-L68), [tdd-profile.md](.specify/memory/tdd-profile.md#L1-L29)

### The Feature Directory Inventory

A feature directory is not a fixed file set; it is a *core* plus *derived* artifacts. The table below is the observed shape across all seven features, with the role each file plays in the grammar pipeline.

| Path (relative to `specs/<NNN-slug>/`) | Role | Produced by |
| -- | -- | -- |
| `spec.md` | The normative document, written in `zuraffa-1.0` | Authoring (`/speckit.specify`) |
| `plan.md` | Technical context, constitution checks, project structure, risks | Authoring (`/speckit.plan`) |
| `research.md` | Decision records with the evidence behind them | Authoring (optional) |
| `data-model.md` | Value types and the validation rules the feature enforces | Authoring (optional) |
| `contracts/*.md` | One file per declared function contract | Authoring (optional) |
| `quickstart.md` | The exact commands that prove the feature works | Authoring (optional) |
| `tasks.md` | Ordered, checkbox task list with `[TEST]` markers | Authoring (`/speckit.tasks`) |
| `tdd/test-list.md` | Behavior rows derived from the spec's ACs and FRs | `speckit.tdd.plan` |
| `tdd/cycle-log.md` | Per-cycle red/green evidence | `speckit.tdd.run` |
| `tdd/verification.md` | Test-first audit, smell rubric, mutation results | `speckit.tdd.verify` |
| `tdd/traceability.md` | FR/AC → behavior mapping, guarded by a spec hash | `speckit.tdd.plan` |
| `tdd/mutant-run.md`, `tdd/ui-ledger.*` | Mutation sweep and UI-behavior ledger | Derived, feature-dependent |

The `002-spec-grammar-refit` plan states this shape explicitly as its own project structure, which is the clearest single statement of the convention in the repo: a feature is six documents, one contract file, a `tdd/` directory of derived records, and the test file the spec demands.
Sources: [plan.md](specs/002-spec-grammar-refit/plan.md#L28-L38), [test-list.md](specs/002-spec-grammar-refit/tdd/test-list.md#L1-L20)

Not every feature fills every slot, and the gaps are informative rather than accidental. `001-auth-port` carries four `tdd/` records, `003-android-auth-adapter` carries seven (adding `traceability.md` and the UI ledger pair), and `007-firebase-auth-provider` carries only `verification.md` — its plan and task records were authored but the derived TDD artifacts were never emitted.
Sources: [tdd directory listing](specs/001-auth-port/tdd), [tdd directory listing](specs/003-android-auth-adapter/tdd), [tdd directory listing](specs/007-firebase-auth-provider/tdd)

## Anatomy of a Conformant Spec

The grammar is a fixed section sequence, and each section contributes one load-bearing element to the parse. A conformant spec is therefore auditable line by line: remove any element and exactly one named violation appears.

```mermaid
flowchart TD
    H["Metadata header<br/>**Template Version**: `zuraffa-1.0`"] --> US["## User Scenarios & Testing *(mandatory)*<br/>### User Story n - title (Priority: Pn)<br/>numbered Given/When/Then + **Type**: marker"]
    US --> EC["### Edge Cases"]
    EC --> REQ["## Requirements *(mandatory)*<br/>### Functional Requirements<br/>- **FR-nnn**: … MUST …<br/>traces: Row, Row.method"]
    REQ --> LC["## Layer Contracts<br/>**Function**: / **Domain**: / **Presentation**:<br/>- `Name`: `sig(Params) -> Return`"]
    LC --> KE["### Key Entities<br/>\\| Entity \\| Fields \\| Purpose \\|"]
    KE --> SC["## Success Criteria *(mandatory)*<br/>### Measurable Outcomes<br/>- **SC-nnn**: …"]
    SC --> AS["## Assumptions<br/>v1 boundary bullets"]
```

The sequence is not enforced as an ordering constraint by the auditor — each check scans for its own element — but the sequence is what the toolchain's parser expects, and every spec in the repo follows it. The `001` spec is the reference implementation: header at lines 1–14, prioritized stories at 16–82, edge cases at 84–94, requirements at 96–148, contracts at 150–158, entities at 160–166, success criteria at 168–177, assumptions at 179–189.
Sources: [spec.md](specs/001-auth-port/spec.md#L1-L96), [spec.md](specs/001-auth-port/spec.md#L150-L189)

| Section | Load-bearing element | Violation when absent |
| -- | -- | -- |
| Metadata header | `**Template Version**: zuraffa-1.0` | `Template Version pin missing — expected **Template Version**: \`zuraffa-1.0\` in the metadata header` |
| User Scenarios & Testing | ≥1 `User Story … (Priority: Pn)` heading | `no prioritized user stories` |
| Acceptance scenarios | ≥1 numbered Given/When/Then + one `**Type**:` per scenario | `acceptance scenario at line N carries no **Type** routing marker` |
| Functional Requirements | `**FR-nnn**:` bullets; `traces:` where a seam is exercised | `FR-nnn exercises the service seam (…) but carries no traces: line` |
| Layer Contracts | `` - `Name`: `name(Params) -> Return` `` rows | `Layer Contracts does not declare the required row "…"` |
| Key Entities | `\| Entity \| Fields \| Purpose \|` header + rows | `Key Entities section missing — expected a 3-column (Entity \| Fields \| Purpose) table` |
| Success Criteria | ≥1 `**SC-` entry | `Success Criteria section carries no **SC-** entries` |
| Assumptions | ≥1 bullet | `Assumptions section carries no bullets` |

The full violation catalogue, the corruption-isolation property, and the frozen-topic data set belong to [The Spec-Grammar Conformance Guard and the Semantic Freeze](25-the-spec-grammar-conformance-guard-and-the-semantic-freeze). What matters for authoring is the mapping above: every section has exactly one thing that makes it real.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L165-L181), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L250-L378), [data-model.md](specs/002-spec-grammar-refit/data-model.md#L24-L32)

## The Metadata Header and the Template Pin

The first grammatically load-bearing line is the pin: `` **Template Version**: `zuraffa-1.0` ``. The scanner is deliberately tolerant about *form* and strict about *value* — the regex is case-insensitive, the backticks are optional, and leading whitespace is allowed, but the captured value must equal `zuraffa-1.0` exactly. Anything else, or nothing at all, is **contract drift**: `zfa tdd plan` exits `3` before parsing a single requirement, and no test list is written. The `002` research note captured that failure verbatim against the pre-refit `001` spec.

The pin's *position* is not constrained — the scanner walks every line and takes the first match — which is why the family shows two header styles. `001` and `002` open with an H1 title and place the pin on line 3; `003` through `007` place the pin on line 1 and follow it with `# Spec: NNN-slug`. Both are conformant. The remaining header fields (`**Feature Branch**`, `**Created**`, `**Status**`, `**Input**`) are metadata for humans and the git extension; only the pin is parsed.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L102-L105), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L165-L181), [research.md](specs/002-spec-grammar-refit/research.md#L3-L21), [spec.md](specs/003-android-auth-adapter/spec.md#L1-L11)

One parser rule is worth internalizing before writing anything else: **fenced code blocks are invisible to every grammar scan**. Before any check runs, the auditor blanks fenced regions while preserving line count, so a `` **Type**: `` marker or a `traces:` line inside a code fence is documentation, never a declaration. The toolchain parser applies the same rule, and the `002` spec lists it as an explicit edge case.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L98-L101), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L143-L153), [spec.md](specs/002-spec-grammar-refit/spec.md#L62-L66)

## User Stories and the `**Type**` Routing Marker

Scenarios are the routing surface of the grammar: each one declares *how* it will be tested, and the strict gate refuses a scenario whose route is undeclared. Three regexes define the shape. A story heading matches `^#{2,6}\s+User Story\b.*\(Priority:\s*P\d` — any level from H2 to H6, but the `(Priority: Pn)` suffix is mandatory. A scenario header matches `^\s*(\d+(?:\.\d+)*)\.?\s*(?:\*\*)?Given(?:\*\*)?` — numbered, and opening with `Given`. A type marker matches `^\s*\*\*Type\*\*:\s*(\S+)\s*$` — one bare token, on its own line, inside the scenario block.

| `**Type**` kind | Intended assertion surface |
| -- | -- |
| `acceptance` | End-to-end behavior through the public seam |
| `widget` | A `testWidgets` pair (view-builder stub + pumped widget) |
| `unit` | An isolated function or value type |
| `theme` | Styling/token resolution |
| `ffi` | Native/foreign-interface boundary |
| `platform` | Platform-channel or host-integration behavior |

The marker rules are strict in three ways that catch real authoring mistakes: a marker outside any scenario is a violation (`**Type** marker at line N sits outside any scenario`), a second marker in the same scenario is a duplicate, and an unrecognized kind is refused with the allowed set enumerated. The `001` reference shows the canonical form — six scenarios across three prioritized stories, each with a single `**Type**: acceptance` line immediately after the Given/When/Then sentence.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L45-L48), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L106-L113), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L183-L246), [spec.md](specs/001-auth-port/spec.md#L31-L38)

The family also demonstrates a permitted variation: `003` through `007` replace the user-story grouping with a flat `## Acceptance Scenarios` section, keeping the numbered Given/When/Then form and the `**Type**` marker. The `003` spec's three scenarios each carry `**Type**: acceptance` at lines 26, 28 and 30, and its traceability record maps them one-to-one to behavior rows `A1`–`A3`. Because the conformance guard is path-scoped to `001`, this lighter shape is convention rather than audited conformance — a distinction covered in the variance section below.
Sources: [spec.md](specs/003-android-auth-adapter/spec.md#L24-L32), [traceability.md](specs/003-android-auth-adapter/tdd/traceability.md#L13-L17)

## Functional Requirements and the `traces:` Continuation Line

An FR bullet matches `^\s*[-*]\s+\*\*FR-\d+\*\*:` and its ID is captured by `\*\*(FR-\d+)\*\*`. The requirement body is free prose in MUST language; the grammar adds one optional-but-conditional continuation. A `traces:` line matches `^\s+traces:\s*(.+)$` — indented, lowercase, colon-terminated — and the **first** such line in an FR block binds. Its value is a comma-separated token list, backticks stripped, where each token names a declared row.

Trace resolution is the grammar's integrity mechanism, and it has one subtlety worth stating precisely: a token may qualify a row's method as `Row.method`, and only the **row part** must be declared. That is the toolchain's disambiguation rule for multi-method contract rows, and `002` added a dedicated behavior (`U9`) mid-loop when the strict gate exposed it. A token whose row is declared nowhere is a **dangling reference**, refused by the strict gate and reported by the guard with the offending token named.

The obligation to trace is triggered by vocabulary, not by section: if an FR block mentions any of `AuthService`, `AuthProvider`, `SessionPort`, `registerAuthDependencies`, `AuthToken`, `AuthIdentity`, `AuthSession`, it must carry a `traces:` line. In the `001` reference every one of FR-001 through FR-008 satisfies this, with traces ranging from a single entity (`FR-006` → `AuthIdentity`) to a three-row service chain (`FR-001` → `AuthService.signIn, SessionPort.save, AuthProvider.signIn`).
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L50-L59), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L115-L117), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L380-L438), [spec.md](specs/001-auth-port/spec.md#L100-L148)

## Layer Contracts: `name(Params) -> Return`

`## Layer Contracts` is where the spec declares its *surface* rather than its behavior. The section is organized by bold layer labels — `**Function**:`, `**Domain**:`, `**Presentation**:` — and each bullet matches `` ^\s*[-*]\s+`([^`]+)`:\s*(.+)$ ``, capturing the row name in backticks and everything after the colon as the signature list. Multiple signatures on one row are separated by `` `, ` `` and each must independently match `^.+\([^)]*\)\s*->\s*.+$`.

Two consequences follow. First, a row is a *name plus at least one well-formed signature*; a truncated signature such as `save(PortableSession)` is a named violation, not a silent pass. Second, the section may legitimately declare an empty layer — `002` does exactly that for Presentation, with the parenthetical `(none — this feature has no UI surface)`, because the feature is a pure-Dart markdown auditor. The `001` reference declares five rows across two layers: `AuthService` and `registerAuthDependencies` under Function, `AuthProvider` and `SessionPort` under Domain.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L118-L139), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L256-L284), [spec.md](specs/001-auth-port/spec.md#L150-L158), [spec.md](specs/002-spec-grammar-refit/spec.md#L86-L96)

The adapter specs show the grammar applied to a different subject without changing shape: `003` declares `AndroidAuthChannel` and `registerAndroidAuthDependencies` under Function, and `AndroidCredentialAuthProvider` plus `AndroidSecureSessionStore` under Domain — the same `name(Params) -> Return` form, with the provider row carrying the port's three-method signature list.
Sources: [spec.md](specs/003-android-auth-adapter/spec.md#L79-L87)

## Key Entities: The 3-Column Table

`### Key Entities` must be a table whose header row matches `^\|\s*Entity\s*\|\s*Fields\s*\|\s*Purpose\s*\|\s*$` (case-insensitive), followed by data rows whose first cell is the entity name. The separator row (`| -- | -- | -- |`) is skipped, and a table that arrives without its header row produces a single violation rather than one per row. For the service spec, three entities are required by name — `AuthToken`, `AuthIdentity`, `AuthSession` — and each must appear as a row.

The table is the trace-resolution target for entity tokens, which is why `002` keeps a row for `AuthToken` even though no FR of that feature traces to it: the row exists so the shared entity vocabulary stays declared and resolvable. That is a small but telling example of the grammar's design — declaration and behavior are separate obligations, and a declared row is cheap while a dangling trace is a hard failure.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L70-L74), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L286-L322), [spec.md](specs/002-spec-grammar-refit/spec.md#L98-L104)

## Success Criteria and Assumptions

The grammar closes with two mandatory sections, and the scanner that validates them is **depth-aware**: a `### Measurable Outcomes` heading nested under `## Success Criteria` does not close the section, because the scanner compares heading levels and only ends a section on a heading at the same or a shallower level. That single rule is what lets the reference specs use the template's nested subheading without accidentally reporting an empty section.

`## Success Criteria` must carry at least one `**SC-` entry — the `001` reference has three, the `002` spec four, each written as a measurable outcome with a baseline where one exists (`SC-001`: `zfa tdd plan 001-auth-port` exits 0, baseline exit 3). `## Assumptions` must carry at least one bullet, and it is also the grammar's designated home for out-of-scope boundaries: `## Out of scope` is **not** a `zuraffa-1.0` template section, so the original `001` prose was relocated into Assumptions with its four bullets preserved in meaning.
Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L325-L378), [spec.md](specs/001-auth-port/spec.md#L168-L189), [spec.md](specs/002-spec-grammar-refit/spec.md#L106-L121)

## What the Grammar Leaves Open

The grammar constrains elements, not prose, and the family exploits that freedom in three visible ways. The table records the observed variance so that a reader diffing two specs does not mistake style for drift.

| Dimension | `001` / `002` (service + refit) | `003` – `007` (adapters, core, provider) |
| -- | -- | -- |
| Title line | `# Feature Specification: <slug> — …` | `# Spec: <NNN-slug>` |
| Pin position | Line 3, after the H1 | Line 1, before the H1 |
| Scenario grouping | `### User Story n - … (Priority: Pn)` | Flat `## Acceptance Scenarios` |
| Extra sections | `### Edge Cases` | `## Summary`; `007` adds `## Risks & Mitigations` |
| Closing section | `## Assumptions` | `## Assumptions` (`007` closes on Risks instead) |
| Contract rows | `AuthService`, `AuthProvider`, `SessionPort`, composition root | Adapter/channel/store classes |
| Required entities | `AuthToken`, `AuthIdentity`, `AuthSession` | Adapter-local entities plus the shared `AuthToken` |

The load-bearing elements — pin, `**Type**` markers, `traces:` lines, contract signatures, the entity table, SC entries, assumption bullets — are present in all seven. What varies is the surrounding narrative scaffolding. The auditor enforces the load-bearing set against `001` by path and generalizes only by convention, a scope decision the `002` spec states as an explicit assumption: future specs are authored from the template directly and acquire their own checks as they land.
Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L115-L121), [spec.md](specs/007-firebase-auth-provider/spec.md#L1-L13), [spec.md](specs/007-firebase-auth-provider/spec.md#L140-L140)

## A Minimal Conformant Spec, End to End

The committed fixture is the shortest document that satisfies every rule, and it is worth reading as the grammar's definition in executable form: pin on line 1, one prioritized story, one `**Type**: acceptance` scenario, one seam-exercising FR with `traces: AuthService, SessionPort`, Function and Domain contract rows with real signatures, a 3-column entity table declaring all three required entities, one `**SC-001**`, one assumption bullet. Fifty-one lines, zero violations.

```markdown
**Template Version**: `zuraffa-1.0`

# Spec: conformance fixture

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sign in (Priority: P1)

**Acceptance Scenarios**:

1. **Given** no session, **When** the user signs in, **Then** the session persists
   **Type**: acceptance

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `AuthService.signIn` MUST authenticate against the provider
  registered under the requested id and persist through the `SessionPort`.
  traces: AuthService, SessionPort
```

The fixture is not only illustrative — it is the guard's test substrate. The conformance suite corrupts it one element at a time (pin removed, marker renamed, trace pointed at a `GhostRow`, signature truncated, entity row deleted) and asserts that each corruption yields exactly one violation naming that element. That property is the practical answer to "did I write a conformant spec?": the grammar is small enough to be validated by a scanner you can read in one sitting.
Sources: [conformant_spec_fixture.md](packages/zuraffa_auth/test/fixtures/conformant_spec_fixture.md#L1-L51), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L62-L160)

## Where to Go Next

The grammar tells you what a spec must contain; the auditor tells you how conformance is proven and how a grammar-only refit is kept semantically frozen — read [The Spec-Grammar Conformance Guard and the Semantic Freeze](25-the-spec-grammar-conformance-guard-and-the-semantic-freeze) next. To see what the toolchain does with a conformant spec once `zfa tdd plan` accepts it — test lists, cycle logs, traceability hashes and verification records — continue to [The TDD Extension Lifecycle: Test Lists, Cycle Logs, and Verification Records](26-the-tdd-extension-lifecycle-test-lists-cycle-logs-and-verification-records). For the behavioral testing vocabulary that the `**Type**` kinds and the mutation sweeps draw on, see [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing), and for the wider argument that specs precede code in this ecosystem, return to [Overview: Typed Authentication for the Zuraffa Ecosystem](1-overview-typed-authentication-for-the-zuraffa-ecosystem).