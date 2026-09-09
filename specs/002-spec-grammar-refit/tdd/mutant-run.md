# Mutant Run: 002-spec-grammar-refit

Deliberate-mutant sweep over the behaviors that had no natural red
(green-first). Protocol: inject one mutant into the subject, observe the
targeted test failing through the profile's single command
(`dart test test/spec_grammar_conformance_test.dart --plain-name "<filter>"`),
revert byte-for-byte from the pre-injection copy, re-observe green.

| id | subject | mutant | observation | verdict |
| -- | ------- | ------ | ----------- | ------- |
| U7 | `specs/001-auth-port/spec.md` (data) | all `best-effort` occurrences removed | `--plain-name "U7:"` -> failed: `frozen normative topic "best-effort" is no longer asserted` | KILLED |
| U8 | `spec_conformance.dart` | `_checkTemplatePin` adds a duplicate entry | `--plain-name "a two-defect spec"` -> expected 2, actual 3 | KILLED |
| contract:A1 | `spec_conformance.dart` | `check` short-circuits to an empty report | `--plain-name "removing the pin"` -> expected violation absent | KILLED |
| contract:A2 | `spec_conformance.dart` | `violations()` returns `List.of(_violations)` | `--plain-name "immutable view"` -> add() no longer throws | KILLED |

Runner: manual injection script (perl in-place edit + /tmp pre-injection
copies); one bad injection recorded honestly in `cycle-log.md` Cycle 3 (single
occurrence left the topic asserted via the story title; survived as expected —
re-injected against all occurrences and killed).

U1..U6 and U9 required no mutants: they were observed naturally red before
their green (missing grammar elements; qualified traces).
