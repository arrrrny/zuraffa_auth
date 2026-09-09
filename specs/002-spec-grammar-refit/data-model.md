# Data Model: 002-spec-grammar-refit

Two plain Dart value types back the conformance guard. No generated entities —
the feature's data is transient (computed in-test, never persisted).

## SpecSource

The spec file under audit.

| Field | Type | Notes |
| -- | -- | -- |
| path | `String` | Repo-relative path, e.g. `specs/001-auth-port/spec.md` |
| markdown | `String` | Full file text as loaded from disk |

## ConformanceReport

The audit result. `ok` is true iff `violations` is empty.

| Field | Type | Notes |
| -- | -- | -- |
| ok | `bool` | Derived: `violations.isEmpty` |
| violations | `List<String>` | One human-readable violation per grammar defect, each naming the missing/invalid element |

## Validation rules (the grammar the guard enforces)

1. `**Template Version**: `zuraffa-1.0`` pin present outside any fenced code block.
2. Every acceptance scenario (numbered Given/When/Then) carries a `**Type**:` marker line.
3. Every FR bullet with a `traces:` line names only declared rows; every FR that exercises a service seam carries one.
4. `## Layer Contracts` declares `AuthService`, `AuthProvider`, `SessionPort`, and the composition root with `` `name(Params) -> Return` `` signatures.
5. `### Key Entities` is a 3-column table (`Entity | Fields | Purpose`) containing `AuthToken`, `AuthIdentity`, `AuthSession`.
6. `## Success Criteria` with `**SC-…**` entries and `## Assumptions` with the v1 boundaries are present.
7. Semantic freeze: each of the 8 frozen normative topic keys (sign-in/typed errors, inclusive refresh window, null-expiry escape, typed refresh failures, best-effort sign-out, single-entry authJson persistence + replace/missing/corrupted, canonical identity + clock stamps, entity round-trip/copyWith/equality, lazy-singleton composition root) still appears in MUST-language under an FR.
