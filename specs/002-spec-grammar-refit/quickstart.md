# Quickstart: 002-spec-grammar-refit

```bash
# 1. suite with the new conformance guard
dart test test/spec_grammar_conformance_test.dart

# 2. full suite (30 auth tests + guard + bootstrap)
dart test

# 3. the toolchain gates, non-mutating (sandbox project root)
TMP=$(mktemp -d)
mkdir -p "$TMP/specs"
cp -r specs/001-auth-port "$TMP/specs/"
zfa tdd plan 001-auth-port --project "$TMP"
zfa tdd plan 001-auth-port --project "$TMP" --strict-routing
```

Expected after the refit: (1) and (2) all green; (3) both gate runs exit 0,
the second explicitly confirming declared routing, and the sandbox copy of the
spec may gain emitted `**Type**` markers it already carries.
