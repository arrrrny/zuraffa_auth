#!/bin/bash
# Blessed CI/dev-clone setup (#22): strip ONLY the out-of-repo dev path
# overrides from the fleet pubspecs.
#
# The member pubspecs' `dependency_overrides` blocks resolve the family
# siblings to paths outside this repository:
#
#   zuraffa:         path: ../../../zuraffa
#   zuraffa_core:    path: ../../../zuraffa_core
#   zuraffa_session: path: ../../../zuraffa_session
#
# Those targets exist only where the fleet checkouts sit side by side on the
# maintainer machine, and the fleet tooling (../zuraffa/scripts/
# update_fleet.sh) regenerates the override blocks — so a committed pubspec
# edit here is not durable. On any machine without the siblings (a fresh
# clone or a CI runner), strip the two stanzas before `pub get` / `analyze`
# / `test` / `publish --dry-run`:
#
#   ./scripts/strip_fleet_overrides.sh
#
# Only stanzas whose path climbs at least three levels are removed; the
# in-repo dev overrides (`path: ../zuraffa_auth`,
# `path: ../zuraffa_auth_platform_interface`) and the fleet `xml` pin stay — the
# per-member package-hygiene tests pin the in-repo paths, and pub drops
# whatever overrides remain from the published graph anyway. Idempotent:
# safe to run repeatedly, a no-op once the stanzas are gone.
#
# Usage: strip_fleet_overrides.sh [repo-root]   (default: this checkout)
set -euo pipefail

ROOT="${1:-$(cd "$(dirname "$0")/.." && pwd -P)}"
if [ ! -d "$ROOT/packages" ]; then
    echo "strip_fleet_overrides.sh: no packages/ under '$ROOT'" >&2
    exit 2
fi

scanned=0
for pubspec in "$ROOT"/packages/*/pubspec.yaml "$ROOT"/packages/*/example/pubspec.yaml; do
    [ -f "$pubspec" ] || continue
    python3 - "$pubspec" <<'PYEOF'
import pathlib
import re
import sys

p = pathlib.Path(sys.argv[1])
t = p.read_text()
for name in ("zuraffa", "zuraffa_core", "zuraffa_session"):
    # Two-line stanza (header + out-of-repo path), optionally preceded by
    # the blank line that separates it from the previous entry. Only paths
    # climbing at least three levels ("../../../...") are stripped: the
    # in-repo dev overrides live one level up ("../<member>").
    t = re.sub(r"\n(?:\n)?  %s:\n    path: (?:\.\./){3,}%s\n" % (name, name),
               "\n", t)
p.write_text(t)
PYEOF
    if grep -q '../../../' "$pubspec"; then
        echo "strip_fleet_overrides.sh: FAIL — $pubspec still carries an out-of-repo path after the strip" >&2
        exit 1
    fi
    scanned=$((scanned + 1))
done

echo "strip_fleet_overrides.sh: scanned $scanned pubspec(s) under $ROOT/packages — out-of-repo dev overrides removed (in-repo overrides and the fleet xml pin untouched; idempotent)"
