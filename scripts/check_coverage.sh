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

# The member list comes from the root pubspec's `workspace:` declaration — the
# same source `dart pub` and `zci workspace` read. A `packages/*/` glob misses
# nested members such as packages/zuraffa_auth/example.
MEMBER_PATHS=()
while IFS= read -r path; do
  [ -n "$path" ] && MEMBER_PATHS+=("$path")
done < <(
  awk '
    /^workspace:[[:space:]]*$/ { in_workspace = 1; next }
    in_workspace && /^[[:space:]]+-[[:space:]]/ {
      sub(/^[[:space:]]+-[[:space:]]*/, "")
      sub(/[[:space:]]+#.*$/, "")
      print
      next
    }
    in_workspace { exit }
  ' pubspec.yaml
)
if [ "${#MEMBER_PATHS[@]}" -eq 0 ]; then
  echo "coverage: no workspace members found in pubspec.yaml" >&2
  exit 1
fi

# A member is keyed in coverage-floor.txt by its path under packages/
# (zuraffa_auth, zuraffa_auth/example, ...); a member outside packages/ keeps
# its full path.
member_id() {
  case "$1" in
    packages/*) printf '%s' "${1#packages/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

member_path() {
  local id path
  id="$1"
  for path in "${MEMBER_PATHS[@]}"; do
    if [ "$(member_id "$path")" = "$id" ]; then
      printf '%s' "$path"
      return 0
    fi
  done
  return 1
}

status=0

# Every workspace member must be accounted for: a floor, or a named exemption.
# A new member with no line here would otherwise be silently ungated.
for path in "${MEMBER_PATHS[@]}"; do
  member="$(member_id "$path")"
  if ! awk -v m="$member" '$1 == m { found = 1 } END { exit !found }' "$FLOORS"; then
    echo "coverage: $member has no entry in $FLOORS (add a floor or an exemption)" >&2
    status=1
  fi
done

# `|| [ -n "$member" ]` also reads a last line without a trailing newline, and
# `dart run` gets /dev/null on stdin so a child that reads stdin cannot consume
# the remaining floor lines.
while read -r member floor reason || [ -n "$member" ]; do
  case "$member" in '' | '#'*) continue ;; esac
  if [ "$floor" = "exempt" ]; then
    echo "coverage: $member exempt${reason:+ — ${reason#\# }}"
    continue
  fi
  path="$(member_path "$member")" || {
    echo "coverage: $member is not a workspace member" >&2
    status=1
    continue
  }
  echo "coverage: $member (floor $floor)"
  ( cd "$path" && dart run zuraffa_ci:zci coverage --min "$floor" < /dev/null ) || status=1
done < "$FLOORS"

exit "$status"
