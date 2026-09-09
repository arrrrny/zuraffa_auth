# Contract: SpecConformance (spec-grammar conformance guard)

The feature's single declared function contract.

```
SpecConformance.check(SpecSource) -> ConformanceReport
```

- **SpecSource** — `{path, markdown}`: the spec file text as loaded from disk.
- **ConformanceReport** — `{ok, violations}`: one named violation per grammar
  defect; `ok == (violations.isEmpty)`.

Guarantees:

- `check` never throws on malformed input — every defect (missing pin, missing
  marker, dangling trace, malformed signature, absent section, semantic drift)
  becomes a violation string naming the element and the expectation.
- Fenced code blocks are invisible to the grammar scans (a `**Type**:` marker
  inside ``` ``` ``` is documentation, mirroring the toolchain parser's rule).

Test-side obligation (the guard in `test/spec_grammar_conformance_test.dart`):

- Drives `check` against the real `specs/001-auth-port/spec.md` on disk and
  asserts `ok` (violations listed verbatim on failure).
- One focused group per grammar element so a corruption names exactly one group.
