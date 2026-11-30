The repository protects its specifications with two distinct guarantees: **grammar conformance** ensures that a spec remains consumable by the `zuraffa-1.0` toolchain, while the **semantic freeze** ensures that a grammar-only refit does not silently remove previously proven behavior. This page examines the pure-Dart auditor, its repository-level test harness, and the precise boundary between those two guarantees.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L1-L7), [spec.md](specs/002-spec-grammar-refit/spec.md#L32-L43)

## Guard Architecture: A Pure Scanner Behind a Repository Test

The implementation separates the **audit subject** from the **repository assertion**. `SpecConformance.check` is a pure function over a `SpecSource` value and returns an immutable `ConformanceReport`; only `SpecSource.fromFile` performs I/O. This makes the auditor deterministic and allows the same logic to run against the real specification on disk or an in-memory fixture without changing the audit path.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L12-L38), [spec-conformance.md](specs/002-spec-grammar-refit/contracts/spec-conformance.md#L5-L11)

```mermaid
flowchart LR
    S["specs/001-auth-port/spec.md"] --> I["SpecSource.fromFile"]
    I --> C["SpecConformance.check"]
    C --> B["Blank fenced code<br/>preserve line count"]
    B --> G["Template and scenario checks"]
    B --> D["Contract and entity checks"]
    B --> E["Section and trace checks"]
    B --> F["Semantic-freeze check"]
    G --> R["ConformanceReport"]
    D --> R
    E --> R
    F --> R
    R --> T["Focused Dart test groups"]
    T --> X["dart test in CI"]
```

The auditor deliberately uses SDK `RegExp` scans rather than a Markdown dependency. The grammar is line-oriented, and mirroring the toolchain parser’s essential rules keeps the guard lightweight while avoiding a second Markdown parsing model.

Sources: [research.md](specs/002-spec-grammar-refit/research.md#L17-L29), [research.md](specs/002-spec-grammar-refit/research.md#L39-L45)

| Component | Responsibility | Important property |
|---|---|---|
| `SpecSource` | Carries the repository-relative path and complete Markdown text | The only component that loads a file |
| `SpecConformance.check` | Runs all grammar and freeze checks | Never throws on malformed input; defects become violations |
| `ConformanceReport` | Exposes `ok` and `violations()` | `ok` is exactly `violations.isEmpty`; the returned list is unmodifiable |
| `spec_grammar_conformance_test.dart` | Asserts the real `001` spec and corrupted fixtures | Locates the repository by walking upward, so package-level and root-level runs agree |

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L12-L43), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L18-L60), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L269-L280)

## The Audit Pipeline and Its Violation Surface

Before scanning, `check` normalizes CRLF input and replaces fenced code blocks with blank lines. The replacement preserves the number of lines, so violations can still name source locations while declarations inside code fences remain invisible. Six ordered passes then accumulate violations: template pin, stories and routing markers, contracts and entities, mandatory sections, traces, and semantic freeze.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L98-L163), [spec-conformance.md](specs/002-spec-grammar-refit/contracts/spec-conformance.md#L15-L19)

The passes are not a whole-document section-order validator. Each pass searches for its own load-bearing element, and the trace pass consumes the declaration set returned by the contract/entity pass. This design is what makes failures diagnostic rather than merely fatal: a missing entity, a malformed signature, and a dangling trace each produce a different named defect.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L143-L163), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L248-L250)

| Audit pass | What it accepts or requires | Representative violation |
|---|---|---|
| Template pin | First matching pin must equal `zuraffa-1.0`; case and optional backticks are tolerated | `Template Version pin missing` or a wrong-version declaration |
| Stories and scenarios | At least one prioritized story and numbered scenario; one recognized `**Type**` per scenario block | `carries no **Type** routing marker`, duplicate marker, unknown kind, or marker outside a scenario |
| Layer Contracts | Required service rows with `name(Params) -> Return` signatures | `malformed signature` or `does not declare the required row` |
| Key Entities | Required three-column table containing `AuthToken`, `AuthIdentity`, and `AuthSession` | Missing header, missing section, or missing required entity |
| Sections | Depth-aware `Success Criteria` with `**SC-` entries and `Assumptions` with bullets | Missing section or section with no qualifying entries |
| Traces | Seam-mentioning FRs require `traces:`; every token must resolve to a declared row | Missing trace line or `traces to undeclared row` |

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L45-L74), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L165-L181), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L183-L246), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L250-L378), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L380-L438)

Trace resolution has one especially important rule: `Row.method` is resolved by its **row prefix**, while any violation names the full token. This accommodates multi-method contract rows without allowing an undeclared row to pass merely because it has been qualified with a method name.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L402-L416), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L132-L141)

## The Semantic Freeze: A Behavioral Checkpoint, Not a Document Hash

The semantic freeze addresses a different failure mode from grammar drift. A refit can add every required marker and still lose the meaning of the original specification by deleting a normative phrase. To prevent that, the guard commits **sixteen frozen topic keys** distilled from the original `001` functional requirements and its v1 boundaries. U7 runs with this default topic set, whereas the grammar-isolation groups pass `topics: []`.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L76-L96), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L62-L130), [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L98-L100)

| Normative area | Frozen key or keys | Deletion the guard detects |
|---|---|---|
| Typed sign-in | `must raise the typed authexception.unknownprovider`; `failed sign-ins must persist nothing` | Loss of the unknown-provider error or failed-sign-in persistence rule |
| Lazy refresh | `now + refreshwindowms >= expiresat`; `must never be refreshed` | Loss of the inclusive boundary or null-expiry escape |
| Typed refresh failures | `not_signed_in`; `refresh_failed`; `unknown_provider` | Loss of a required failure vocabulary |
| Sign-out | `best-effort` | Rewriting sign-out without its best-effort semantics |
| Persistence anchor | `authjson` | Loss of the single-entry storage vocabulary |
| Canonical identity | `auth-<providerid>-<subject>`; `createdat == updatedat` | Loss of identity construction or creation-time semantics |
| Entity contracts | `round-trip tojson → fromjson preserving every field`; `copywith must replace only the given fields` | Loss of serialization or copy semantics |
| Composition and v1 boundaries | `lazy singleton`; `filesessionstore`; `multi-session / multi-account support` | Loss of composition semantics or an original scope boundary |

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L79-L96), [spec.md](specs/001-auth-port/spec.md#L100-L148), [spec.md](specs/001-auth-port/spec.md#L179-L189)

The implementation is intentionally **lexical**, not semantic in the strong sense. It removes backticks, lowercases the document, collapses whitespace, and checks whether each normalized topic occurs anywhere in the unfenced text. It does not parse whether a phrase occurs under an FR, verify that it remains normative, or prove that no new behavior has been added.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L440-L457)

That distinction matters when interpreting the guarantee. The freeze is a fixed set of required substrings—not a checksum, snapshot, or full semantic diff. It catches removal of the committed anchors, while the specification’s broader “no new normative behavior” statement remains a review obligation rather than something the current scanner proves.

Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L38-L43), [spec.md](specs/002-spec-grammar-refit/spec.md#L81-L82), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L445-L456)

The freeze is also deliberately scoped to the `001` refit. The test loads `specs/001-auth-port/spec.md` by path, and the required service rows, entities, and frozen keys are constants for that service specification. The feature explicitly describes this as path-targeted protection that generalizes by authoring convention, not as an automatic audit of every future spec.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L35-L38), [spec.md](specs/002-spec-grammar-refit/spec.md#L115-L120)

## Failure Isolation and the Corruption Contract

The test harness turns conformance into a durable repository gate rather than a one-time migration check. It loads the real `001` specification once, then each grammar group filters the report for only its own violation markers. Consequently, an unrelated defect elsewhere in the document does not make every test fail; the group responsible for the corrupted element is the one that reports it.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L7-L17), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L40-L60)

A separate minimal fixture supplies the **corruption contract**. Synthetic checks disable the freeze with `topics: []`, allowing the tests to isolate grammar behavior from the real specification’s frozen vocabulary. The two-defect test changes both the template pin and the routing marker, then requires exactly two violations, each naming its affected element.

Sources: [conformant_spec_fixture.md](packages/zuraffa_auth/test/fixtures/conformant_spec_fixture.md#L1-L51), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L57-L60), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L143-L173)

| Injected defect | Expected diagnostic | Guard property demonstrated |
|---|---|---|
| Replace the pin with `legacy-0.9` | Template Version violation | Wrong versions are rejected, not merely missing pins |
| Rename `**Type**` to `**Kind**` | Missing `**Type**` marker | Routing declarations cannot silently disappear |
| Point a trace at `GhostRow` | Undeclared-row violation naming `GhostRow` | Trace resolution is closed over declared rows |
| Truncate a contract signature | Malformed-signature violation | A row name alone is insufficient |
| Delete the `AuthToken` entity row | Required-entity violation | Entity declarations are mandatory |
| Remove every `best-effort` occurrence | Frozen-topic violation | Semantic deletion is independent of grammar validity |
| Return a mutable violation list | `UnsupportedError` on mutation | Report contents cannot be altered by callers |

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L200-L266), [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L269-L280), [mutant-run.md](specs/002-spec-grammar-refit/tdd/mutant-run.md#L9-L14)

The recorded evidence shows why this harness is more than a collection of positive assertions. U1–U6 were naturally red against the legacy specification, and U9 was added after the strict toolchain gate exposed the method-qualification rule. The green-first behaviors were then challenged with deliberate mutants: duplicate violations, a short-circuiting `check`, a mutable report, and deletion of `best-effort` were all killed.

Sources: [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L21-L36), [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L74-L88), [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L24-L30)

One mutant detail exposes the freeze’s substring nature precisely: removing only one `best-effort` occurrence survived because another occurrence still asserted the topic. The protocol therefore removed **all** occurrences before the test failed. This is correct behavior for a presence check, but it illustrates why the frozen keys should be treated as behavioral anchors rather than exhaustive semantic proof.

Sources: [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L47-L54), [mutant-run.md](specs/002-spec-grammar-refit/tdd/mutant-run.md#L16-L22)

## Operational Behavior in CI and at the Authoring Boundary

The guard is not a standalone script that maintainers must remember to invoke. It is part of the `zuraffa_auth` package suite, and the package’s CI job runs `dart test -j 2` on pushes and pull requests. A specification regression therefore fails through the same gate as a library regression.

Sources: [test.yml](.github/workflows/test.yml#L13-L16), [test.yml](.github/workflows/test.yml#L31-L52), [test.yml](.github/workflows/test.yml#L93-L100)

For a focused local run, execute the guard from `packages/zuraffa_auth` with `dart test test/spec_grammar_conformance_test.dart`. The upward path resolver means the same test can also run from the repository root, which is useful when reproducing CI behavior in the repository’s broader offline gate.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L14-L33), [test.yml](.github/workflows/test.yml#L93-L100)

| Change to the protected specification | Guard result | Correct interpretation |
|---|---|---|
| Remove a required grammar element | Named grammar violation | Repair the declaration; do not weaken the test |
| Remove all occurrences of a frozen topic | Semantic-drift violation | Restore the behavior or explicitly supersede the freeze through a new specification effort |
| Reword prose while retaining every frozen key | Pass | The presence guard is satisfied; semantic review is still required |
| Change the template to another version | Wrong-version violation | A grammar migration must deliberately update the pin and guard contract |
| Add a declaration inside a fenced code block | No declaration credit | Fenced content is documentation, not a machine-readable declaration |

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L143-L181), [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L440-L457), [spec-conformance.md](specs/002-spec-grammar-refit/contracts/spec-conformance.md#L15-L19)

The recorded feature verification closed with eighteen guard tests and a forty-eight-test full suite, with all eight feature criteria covered. Those numbers are historical evidence for this guard’s implementation; the durable mechanism is the executable test itself, which continues to run after the migration record has become historical.

Sources: [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L13-L18), [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L43-L61), [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L108-L113)

## Where to Go Next

For the section-by-section authoring grammar that this guard protects, read [Spec Layout and the zuraffa-1.0 Document Grammar](24-spec-layout-and-the-zuraffa-1-0-document-grammar). For the lifecycle records that capture how the guard was driven red and green, continue with [The TDD Extension Lifecycle: Test Lists, Cycle Logs, and Verification Records](26-the-tdd-extension-lifecycle-test-lists-cycle-logs-and-verification-records). To understand the deliberate-mutant method used to challenge its green-first behaviors, see [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](27-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).