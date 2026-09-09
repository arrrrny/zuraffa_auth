# Plan: 002-spec-grammar-refit

**Branch**: `feat/spec-grammar-refit` | **Spec**: [spec.md](spec.md) | **Input**: issue #6

## Summary

Refine `specs/001-auth-port/spec.md` to the `zuraffa-1.0` template grammar
(grammar-only refit; the 8 FRs' normative semantics are preserved) and add a
Dart conformance guard that keeps it conformant.

## Technical Context

| Dimension | Decision |
| -- | -- |
| Language/stack | Dart (pure, no Flutter) — matches the package and the TDD profile |
| Test runner | `dart test` (profile: `.specify/memory/tdd-profile.md`) |
| New dependencies | **none** — the guard parses markdown with the SDK (`RegExp`, `File`) |
| Subject under test | `specs/001-auth-port/spec.md` (a file — the "implementation" of this feature is the refined spec itself) |
| Toolchain gates | `zfa tdd plan 001-auth-port [--strict-routing]`, run from a sandbox project root (`--project`) so 001's committed `tdd/` history is untouched |
| Scale | 1 new test file, 1 rewritten spec file, plan/task artifacts |

## Constitution checks

- **Library-first, no Flutter**: satisfied — the guard is a pure Dart test; no UI surface (Presentation layer contract row intentionally empty).
- **Test-first**: every behavior is written red before the refinement lands; the refit's honest red is real (the current spec genuinely fails every grammar check — verified: `zfa tdd plan` exits with contract drift today).
- **Evidence over claims**: gate runs captured verbatim (exit code + output) in the cycle log.

## Project structure

```
specs/002-spec-grammar-refit/
  spec.md plan.md data-model.md research.md quickstart.md tasks.md
  contracts/spec-conformance.md
  tdd/            # test-list.md, cycle-log.md, verification.md (derived)
test/
  spec_grammar_conformance_test.dart   # new — the conformance guard
specs/001-auth-port/spec.md            # rewritten in the zuraffa-1.0 grammar
```

## Risks

- The toolchain's strict gate may demand exact declaration shapes (signature grammar, marker placement) — mitigated by matching the parser's accepted syntax (research.md) and by running the real gates as acceptance evidence.
- The conformance guard must not diverge from the parser's semantics (e.g. fenced-code-block blindness) — the guard mirrors the parser's key rules and documents where it is deliberately stricter/looser.
