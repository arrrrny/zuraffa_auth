#!/usr/bin/env bash
# check_coverage.sh — the workspace's per-member line-coverage gate.
#
# `zci coverage` measures ONE package's own lib/ (at a workspace root there is
# no lib/ to measure), so the gate runs it once per member from that member's
# own directory. The floors live in coverage-floor.txt: a floor is the member's
# measured percentage truncated to two decimals (zci compares hundredths by
# flooring both sides), so it passes on the run that produced it and only ever
# ratchets up.
#
# zuraffa_auth_firebase is a Flutter member: `zci coverage` runs `dart test`,
# which cannot load it (dart:ui). It is exempt BY NAME in coverage-floor.txt and
# its suite still runs in the workspace test step.
#
# Policy and the measured record: docs/coverage-policy.md.
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." >/dev/null 2>&1; pwd -P)"
cd "$ROOT_DIR"
FLOORS=coverage-floor.txt

status=0

# Every workspace member must be accounted for: a floor, or a named exemption.
# A new member with no line here would otherwise be silently ungated.
for dir in packages/*/; do
  member="$(basename "$dir")"
  if ! grep -qE "^${member}[[:space:]]" "$FLOORS"; then
    echo "coverage: $member has no entry in $FLOORS (add a floor or an exemption)" >&2
    status=1
  fi
done

while read -r member floor reason; do
  case "$member" in '' | '#'*) continue ;; esac
  if [ "$floor" = "exempt" ]; then
    echo "coverage: $member exempt${reason:+ — ${reason#\# }}"
    continue
  fi
  echo "coverage: $member (floor $floor)"
  ( cd "packages/$member" && dart run zuraffa_ci:zci coverage --min "$floor" ) || status=1
done < "$FLOORS"

exit "$status"
