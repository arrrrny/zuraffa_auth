The `zuraffa_auth` repo holds two invariants that no ordinary test can protect: a markdown document must stay parseable by an external toolchain, and a grammar refactor of that document must not change a single normative claim. This page documents the mechanism that enforces both — `SpecConformance.check`, a pure-Dart, line-oriented auditor that turns every grammar defect and every semantic drift into one named violation string, plus the `dart test` guard that runs it against the real spec on every suite execution. The scope here is the guard's architecture, its deliberate divergences from the toolchain parser, the frozen-topic data set, and the corruption-isolation property that makes a failure self-diagnosing. The grammar itself — what `zuraffa-1.0` requires and why — is documented in [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar); mutation-testing methodology is in [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing).

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L1-L8) [spec-conformance.md](specs/002-spec-grammar-refit/contracts/spec-conformance.md#L1-L26)

## Two Freezes, One Scanner

The feature that produced this guard (`002-spec-grammar-refit`, issue #6) had a peculiar subject: the "implementation" is a rewritten markdown file, and the test is the durable artifact. That inversion forces two distinct invariants. **Grammar conformance** asserts that `specs/001-auth-port/spec.md` still declares every element `zfa tdd plan` gates on — the template pin, prioritized stories, `**Type**` routing markers, resolvable `traces:`, Layer Contracts signatures, the Key Entities table, Success Criteria and Assumptions. **Semantic freeze** asserts the opposite direction: that the refit added and removed no behavior, verified by requiring sixteen frozen normative topic keys distilled from the original FR-001..FR-008 to remain literally asserted in the refined text. The first invariant protects the toolchain contract; the second protects the audit trail. Both run inside a single `check` call, and both report through the same `ConformanceReport`.

Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L70-L84) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L76-L96)

The pipeline below is the whole guard. Read it as a fixed sequence: the markdown is normalized and blanked first, then six scanners accumulate into one violation list, with the contract/entity scanner additionally returning the declared-row set that the trace scanner needs for resolution.

```mermaid
flowchart TD
    A["SpecSource {path, markdown}"] --> B["normalize CRLF + blank fenced blocks"]
    B --> C["_checkTemplatePin"]
    B --> D["_checkStoriesAndTypeMarkers"]
    B --> E["_checkLayerContractsAndEntities"]
    B --> F["_checkSections"]
    E -->|"declaredRows ∪ entities"| G["_checkTraces"]
    B --> H["_checkSemanticFreeze"]
    C --> I["violations: List&lt;String&gt;"]
    D --> I
    E --> I
    F --> I
    G --> I
    H --> I
    I --> J["ConformanceReport {ok, violations()}"]
```

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L141-L163)

## Anatomy of `check`: Six Scanners, One Report

`check` is a `static` method on an `abstract final class`, so the subject has no instances and no state — the audit is a pure function of the file text plus an injectable topic list. Its signature is `check(SpecSource, {List<String> topics = frozenTopics})`, and that optional parameter is not decoration: the test suite passes `topics: []` for every grammar-element group so that a semantic-freeze violation can never leak into, or mask, a grammar assertion. Each group therefore asserts only its own element, which is the mechanism behind the one-corruption-one-failure property described later.

| Scanner | Grammar element enforced | Representative violation (verbatim) |
| -- | -- | -- |
| `_checkTemplatePin` | `**Template Version**: zuraffa-1.0` in the header | `Template Version pin missing — expected **Template Version**: \`zuraffa-1.0\` in the metadata header` |
| `_checkStoriesAndTypeMarkers` | prioritized `### User Story n … (Priority: Pn)` sections; one `**Type**:` marker per numbered Given/When/Then scenario, kind ∈ routingKinds | `acceptance scenario at line 34 carries no **Type** routing marker` |
| `_checkLayerContractsAndEntities` | `## Layer Contracts` bullets with `name(Params) -> Return` signatures; 3-column `### Key Entities` table | `Layer Contracts row "SessionPort" declares malformed signature …` |
| `_checkSections` | non-empty `## Success Criteria` (`**SC-`) and `## Assumptions` | `Success Criteria section carries no **SC-** entries` |
| `_checkTraces` | seam-exercising FRs carry `traces:`; no trace name dangles | `FR-005 traces to undeclared row "GhostRow" (dangling reference …)` |
| `_checkSemanticFreeze` | every frozen topic key still asserted | `frozen normative topic "best-effort" is no longer asserted (semantic drift …)` |

Two structural details are worth an advanced reader's attention. First, the routing-kind vocabulary is a closed set — `acceptance, widget, unit, theme, ffi, platform` — so an invented marker is a violation rather than a silent fallback, which is precisely the failure mode the strict toolchain gate also refuses. Second, `_checkLayerContractsAndEntities` is the only scanner with a return value: it yields `declaredRows ∪ entities`, the resolution universe for traces. Trace integrity is therefore not checked in isolation but against what the document actually declares, which is why a Key Entities row can satisfy a trace just as a Layer Contracts row can.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L41-L74) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L248-L323) [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L57-L60)

## Fenced-Code Blindness and the Blanking Pass

The guard's fidelity to the toolchain rests on one rule stated in the contract: fenced code blocks are invisible to the grammar scans, because a `**Type**:` marker inside a triple-backtick block is documentation, not a declaration. The implementation honors this with a single normalization step before any scanner runs — CRLF is folded to LF, then every fenced block matched by a multiline regex is replaced by an equal number of newlines. Line numbers are thereby preserved (a violation can still name line 34) while the block's contents become blank space. Every scanner, including the semantic-freeze scan, operates on that blanked text, so the blindness is uniform rather than per-scanner. The toolchain's own parser applies the same rule to its template-version marker, which is why the guard can claim to mirror it without importing it.

Sources: [spec-conformance.md](specs/002-spec-grammar-refit/contracts/spec-conformance.md#L13-L19) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L98-L101) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L147-L153) [research.md](specs/002-spec-grammar-refit/research.md#L17-L29)

## Trace Resolution and the `Row.method` Qualification Rule

Trace checking is where the guard and the external toolchain had to be reconciled mid-implementation, and the resolution rule that emerged is the most transferable idea on this page. `_checkTraces` accumulates each FR bullet's block, extracts the first `traces:` continuation line, splits it on commas, strips backticks, and then resolves each token by taking only the part before the first `.` — the **row part** — while the violation message still names the full token. A trace of `AuthService.signIn` therefore resolves when `AuthService` is declared, even though the contract row declares several methods. This mirrors the toolchain's disambiguation rule for multi-method contract rows, and it was discovered empirically: the first acceptance gate run refused the refined spec with `ambiguous declared trace — behavior "U5" (FR-005) traces contract row "SessionPort" which declares 4 methods (save, load, list, delete) — the FR prose matches none of them`. The fix was to qualify traces to the methods each FR actually exercises and to teach the resolver the row-prefix rule, logged as Cycle 7 with its own red observation.

The inverse case is equally deliberate: an FR that mentions a seam name (`AuthService`, `SessionPort`, `registerAuthDependencies`, the three entities) but carries no `traces:` line at all is itself a violation. The guard thus enforces both directions of the trace contract — presence where a seam is exercised, and resolvability where a trace exists.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L380-L438) [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L74-L88) [test-list.md](specs/002-spec-grammar-refit/tdd/test-list.md#L40-L40)

## Semantic Freeze as Data, Not Prose

The freeze is not a diff and not a reviewer's judgment; it is a committed `static const List<String>` of sixteen normalized topic keys, and the scan is a substring test after aggressive normalization — backticks stripped, case folded, all whitespace runs collapsed to a single space. That normalization is what makes the freeze robust to grammar reflow: rewrapping a paragraph, re-capitalizing a heading, or moving a phrase between sections does not trip it, but deleting the claim does. The keys are distilled from the original eight FRs plus the v1 boundaries, and they span the whole behavioral surface: the typed `unknown_provider` raise, `failed sign-ins must persist nothing`, the inclusive window predicate `now + refreshwindowms >= expiresat`, the `must never be refreshed` null-expiry escape, the three typed refresh failures (`not_signed_in`, `refresh_failed`, `unknown_provider`), `best-effort` sign-out, the single `authjson` entry, the canonical identity key `auth-<providerid>-<subject>`, the `createdat == updatedat` stamp, JSON round-trip and `copyWith` field-replacement semantics, the `lazy singleton` composition rule, `FileSessionStore`, and the `multi-session / multi-account support` boundary.

| Freeze cluster | Keys | Protects |
| -- | -- | -- |
| Sign-in | `must raise the typed authexception.unknownprovider`, `failed sign-ins must persist nothing` | provider-mediated auth, no partial writes |
| Refresh window | `now + refreshwindowms >= expiresat`, `must never be refreshed` | inclusive boundary, null-expiry escape |
| Typed failures | `not_signed_in`, `refresh_failed`, `unknown_provider` | recoverable error taxonomy |
| Sign-out | `best-effort` | unconditional clear |
| Persistence | `authjson` | single-entry storage contract |
| Identity | `auth-<providerid>-<subject>`, `createdat == updatedat` | canonical mapping, clock stamps |
| Entities | `round-trip tojson → fromjson preserving every field`, `copywith must replace only the given fields` | serialization semantics |
| Composition & scope | `lazy singleton`, `filesessionstore`, `multi-session / multi-account support` | DI contract, v1 boundary |

Because the list is data, extending the freeze is a one-line change with an immediate red — and the mutation record proves the scan bites: removing every `best-effort` occurrence from the refined spec produced exactly `frozen normative topic "best-effort" is no longer asserted`. The first injection attempt removed only one occurrence and **survived**, because the story title still asserted the topic; that survivor is recorded honestly in the mutant matrix rather than quietly re-run.

Sources: [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L76-L96) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L440-L457) [mutant-run.md](specs/002-spec-grammar-refit/tdd/mutant-run.md#L9-L19) [data-model.md](specs/002-spec-grammar-refit/data-model.md#L24-L32)

## The Isolation Property: One Corruption, One Named Failure

The guard's practical value is diagnostic precision, and that is an asserted property rather than a hope. A committed fixture, `test/fixtures/conformant_spec_fixture.md`, is a minimal conformant spec — pin, one prioritized story with a `**Type**: acceptance` scenario, one seam-exercising FR with `traces: AuthService, SessionPort`, Layer Contracts rows with real signatures, a 3-column entity table, one `**SC-001**`, one assumption bullet. The contract group corrupts it two ways at once (pin to `legacy-0.9`, `**Type**:` renamed to `**Kind**:`) and asserts `violations().length == 2` with each element named. Five further tests corrupt exactly one element each — pin removal, marker removal, `GhostRow` trace, a signature truncated to `save(PortableSession)`, and deletion of the `AuthToken` entity row — and assert the corresponding named violation. This is the SC-004 acceptance criterion expressed as an executable property, and it is corroborated externally: corrupting the sandbox copy's pin makes the real toolchain refuse with `contract drift — template version "legacy-0.9" is not a known zuraffa template version (known: zuraffa-1.0)`.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L143-L173) [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L200-L266) [conformant_spec_fixture.md](packages/zuraffa_auth/test/fixtures/conformant_spec_fixture.md#L1-L51) [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L101-L106)

The fixture also did something less advertised: it caught three guard defects during the first red cycle, before that red was accepted as honest. Empty parameter lists (`signOut()`) were wrongly flagged as malformed signatures; `traces:` lines were missed because the regex lacked `multiLine`; and `###` sub-headings were closing the enclosing `##` section scan because the depth function counted indentation instead of heading levels. All three are now correct in the shipped scanner, and the section walker explicitly treats a deeper heading as staying inside its parent — which is why `### Measurable Outcomes` does not terminate `## Success Criteria`.

Sources: [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L21-L36) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L325-L378)

## Running the Guard From Any Working Directory

The suite must behave identically from the repo root and from `packages/zuraffa_auth`, because CI runs the package matrix with `working-directory: packages/<member>` while a maintainer typically runs `dart test` at the root. The test solves this with `_repoFilePath`, a walk-up resolver that ascends from `Directory.current` until it finds the monorepo-rooted relative path, and — if it reaches the filesystem root without a hit — returns the original relative path so the failure names what was not found rather than throwing an opaque error. The subject is then loaded via `SpecSource.fromFile`, and the library itself is reached through a direct `src` import: `spec_conformance.dart` is deliberately **not** exported from `zuraffa_auth.dart`, so the guard is test infrastructure, not public API.

Sources: [spec_grammar_conformance_test.dart](packages/zuraffa_auth/test/spec_grammar_conformance_test.dart#L14-L38) [zuraffa_auth.dart](packages/zuraffa_auth/lib/zuraffa_auth.dart#L16-L25) [test.yml](.github/workflows/test.yml#L46-L52)

## Corroboration With the Real Toolchain, Non-Mutating

The guard is a mirror, and a mirror needs an external reference. That reference is the actual `zfa tdd plan` gate, run against a **sandbox project root** via `--project <tmp>` so that `specs/001-auth-port/tdd/` — the committed historical evidence — stays byte-identical. The recorded evidence is unambiguous: post-refit both `zfa tdd plan 001-auth-port --project <sandbox>` and the same command with `--strict-routing` exit 0, deriving 27 behaviors with every route declared; pre-refit the same command exited 3 with `contract drift — missing **Template Version** marker`. The two layers therefore fail independently and name the same elements, which is the strongest available argument that the guard has not diverged from the parser.

```mermaid
flowchart LR
    subgraph Local["Every dart test run"]
        G["spec_grammar_conformance_test.dart"] --> S["SpecConformance.check"]
        S --> R["ConformanceReport"]
    end
    subgraph Sandbox["Acceptance evidence, non-mutating"]
        P["zfa tdd plan --project &lt;tmp&gt;"] --> Q["exit 0 + derived test list"]
        P2["zfa tdd plan --strict-routing"] --> Q
    end
    R -.->|"same grammar, same named elements"| Q
```

Sources: [quickstart.md](specs/002-spec-grammar-refit/quickstart.md#L3-L20) [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L90-L106) [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L17-L19) [research.md](specs/002-spec-grammar-refit/research.md#L31-L37)

## Deliberate Divergence: Where the Guard Is Stricter

A conformance guard that exactly duplicated the parser would add nothing. The guard is intentionally stricter in two documented places, and both are the feature's own requirements rather than drift: it requires the `## Success Criteria` and `## Assumptions` sections that the template marks mandatory, and it requires the four service contract rows (`AuthService`, `AuthProvider`, `SessionPort`, `registerAuthDependencies`) plus the three entities by name. The verification audit records this explicitly under smells — none high — precisely because the divergence is declared. The practical consequence for a maintainer is that a spec can satisfy the toolchain gate and still fail the guard; the guard is the local, fast, stricter subset that runs on every `dart test`, while the toolchain gate remains the authoritative external check.

Sources: [research.md](specs/002-spec-grammar-refit/research.md#L39-L45) [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L63-L68) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L61-L74)

## Extending the Guard to a New Spec

The design generalizes by convention rather than by configuration: the guard targets `specs/001-auth-port/spec.md` by path, and a future spec gets its own check as it lands. Adding coverage is therefore a three-step operation with no changes to the scanner. First, add the spec's frozen topic keys to a new list (or extend `frozenTopics`) so its normative claims are pinned. Second, add a group to the suite that resolves the new path with `_repoFilePath` and calls `check` with `topics:` set to that list, keeping the grammar groups on `topics: []` so failures stay isolated. Third, run the deliberate-corruption check on the new spec's own fixture to confirm the one-corruption-one-group property still holds. The seam and entity name lists (`seamNames`, `requiredContractRows`, `requiredEntities`) are the only constants that may need widening, and widening them tightens every spec audited by the same subject — which is the intended coupling.

Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L115-L121) [spec_conformance.dart](packages/zuraffa_auth/lib/src/spec_conformance/spec_conformance.dart#L50-L74) [tasks.md](specs/002-spec-grammar-refit/tasks.md#L37-L43)

## What Is Frozen, and What Is Not

The freeze has an explicit perimeter, and staying inside it is what makes the mechanism trustworthy. Frozen: the spec's normative semantics (the sixteen topics), the library code, the auth behavior suite, and the committed `tdd/` artifacts of 001. Not frozen: the template pin itself — `zuraffa-1.0` is the sole version zfa 6.2.2 knows, and a future grammar bump is a future refit spec's job, not this guard's. Also out of scope: real-device verification, since the subject is a markdown file and a pure-Dart scanner with no platform channel involved.

| Dimension | State | Rationale |
| -- | -- | -- |
| FR-001..FR-008 semantics | frozen (16 topic keys) | a grammar refit never redefines behavior |
| `lib/`, auth behavior suite | frozen (untouched) | the feature reads the spec, it does not ship code |
| `specs/001-auth-port/tdd/` history | frozen (byte-identical) | gate evidence runs from a `--project` sandbox |
| Template version pin | `zuraffa-1.0`, not bumped here | a grammar bump belongs to a future refit |
| Real-device behavior | not applicable | no platform channel in the subject |

Final state at the audited SHA: 48 tests green (30 baseline untouched + 18 guard), `dart analyze` clean, mutation sweep 4/4 killed with zero survivors, and both toolchain gates exiting 0.

Sources: [spec.md](specs/002-spec-grammar-refit/spec.md#L62-L66) [spec.md](specs/002-spec-grammar-refit/spec.md#L115-L121) [verification.md](specs/002-spec-grammar-refit/tdd/verification.md#L1-L19) [cycle-log.md](specs/002-spec-grammar-refit/tdd/cycle-log.md#L108-L113)

## Where to Go Next

To understand the grammar the guard enforces, read [Spec-Driven Development Layout and the zuraffa-1.0 Grammar](23-spec-driven-development-layout-and-the-zuraffa-1-0-grammar). For the mutation protocol that validated the guard's green-first behaviors, see [Test Strategy: Scripted Seams, In-Memory Doubles, and Mutation Testing](25-test-strategy-scripted-seams-in-memory-doubles-and-mutation-testing). To see the guard execute inside the offline gate, follow [Running the Full CI Gate Offline with local_ci.sh](4-running-the-full-ci-gate-offline-with-local_ci-sh); for the mono-version and publish gates that complete the pipeline, continue to [Release Pipeline: Mono-Version Bump, CHANGELOG Propagation, and Publish Order](26-release-pipeline-mono-version-bump-changelog-propagation-and-publish-order).