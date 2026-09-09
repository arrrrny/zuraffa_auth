# Research: 002-spec-grammar-refit

## Decision: pin to `zuraffa-1.0`

`SpecParser.knownTemplateVersions` (zuraffa 6.2.2,
`lib/src/plugins/tdd/services/spec_parser.dart`) contains exactly one version:
`latestTemplateVersion = 'zuraffa-1.0'`. A spec declaring anything else — or
nothing — is contract drift: plan exits 3 before parsing. Verified live against
this repo before the refit:

```
$ zfa tdd plan 001-auth-port
zfa tdd plan: contract drift — missing `**Template Version**` marker
(spec: specs/001-auth-port/spec.md). No test list was written.
```

## Accepted syntax (from the parser source)

- Template pin: `**Template Version**: `zuraffa-1.0`` (regex
  `_templateVersionMarker`, case-insensitive, backticks optional; markers
  inside fenced code blocks are ignored).
- Type markers: `**Type**: acceptance` on its own line following the scenario's
  Given/When/Then header (`**Type**` continuation, issue #1186).
- Traces: an indented `traces: A, B` continuation line under an FR bullet
  (`_tracesLine = ^\s+traces:\s*(.+)$`); first `traces:` in the FR block binds;
  every token must resolve to a declared row or the strict gate refuses.
- Layer Contracts: `## Layer Contracts` heading, bold layer labels (`**Function**:`),
  bullets `` - `Name`: `sig`, `sig` `` with `name(Params) -> Return` signatures.
- Key Entities: 3-column `| Entity | Fields | Purpose |` table.

## Decision: gate evidence from a sandbox project root

`zfa tdd plan <feature> --project <root>` exists precisely so tools can gate a
spec without mutating the working tree (the flag's documented purpose: "Tests
pass the temp fixture root here instead of mutating Directory.current"). The
refined spec is copied into a temp project root for the acceptance gate runs,
keeping 001's committed `tdd/` artifacts (PR #4 evidence) byte-identical.

## Decision: hand-rolled markdown scans in the guard

The guard uses SDK `RegExp` scanning (mirroring the parser's key rules) rather
than pulling a markdown dependency: zero new deps, and the grammar elements are
line-oriented by design. Where the guard is deliberately stricter than the
parser (e.g. requiring the SC/Assumptions sections the template marks
mandatory), the divergence is documented in the contract.
