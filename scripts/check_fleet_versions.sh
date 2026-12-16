#!/bin/bash
# Fleet version consistency (issue #20, spec 1205 FR-11): the mono version
# policy is a gate, not prose. Every member publishes at one fleet version,
# `zuraffa_core` constraints ride at ^<version>, and the README install guide
# names the same version. Wired into .github/workflows/test.yml.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
MEMBERS=(zuraffa_auth zuraffa_auth_platform_interface zuraffa_auth_android zuraffa_auth_ios zuraffa_auth_macos zuraffa_auth_firebase)

version_of() {
  sed -n 's/^version: //p' "$ROOT/packages/$1/pubspec.yaml" | head -1 | tr -d '[:space:]'
}

constraint_of() {
  sed -n "s/^  $2: //p" "$ROOT/packages/$1/pubspec.yaml" | head -1 | tr -d '[:space:]'
}

fleet="$(version_of zuraffa_auth)"
fail=0

for member in "${MEMBERS[@]}"; do
  version="$(version_of "$member")"
  if [ "$version" != "$fleet" ]; then
    echo "FAIL: $member is $version, fleet version is $fleet" >&2
    fail=1
  fi
  constraint="$(constraint_of "$member" zuraffa_core)"
  if [ "$constraint" != "^$fleet" ]; then
    echo "FAIL: $member constrains zuraffa_core as $constraint, expected ^$fleet" >&2
    fail=1
  fi
done

if ! grep -q -- "zuraffa_auth: ^$fleet" "$ROOT/README.md"; then
  echo "FAIL: README install guide does not mention $fleet" >&2
  fail=1
fi

if [ "$fail" -eq 0 ]; then
  echo "OK: all members and the zuraffa_core constraint agrees at $fleet; README install guide shows it"
fi
exit "$fail"
