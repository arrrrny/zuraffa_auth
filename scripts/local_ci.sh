#!/usr/bin/env bash
# local_ci.sh — run THIS repo's CI gate locally, the same steps GitHub Actions runs.
#
# Standardized on the zuraffa_ci engine (issue #58): this script no longer
# carries its own workflow runner. It pins the zuraffa_ci engine, guards the
# activated engine against that pin, then delegates to the standardized runner
# (`zuraffa_ci:local_ci`), which reproduces this repository's pull_request
# workflows locally. There is no second copy of the gate to drift from — edit
# the workflow and the local run changes with it.
#
# Usage (flags are forwarded to the standardized runner):
#   ./scripts/local_ci.sh                  run the gate (every job, in order)
#   ./scripts/local_ci.sh --dry-run        print the standardized job plan, run nothing
#   ./scripts/local_ci.sh --plan           alias for --dry-run
#   ./scripts/local_ci.sh --list           list workflows, triggers and jobs
#   ./scripts/local_ci.sh --job <id>       run one job (by job id)
#   ./scripts/local_ci.sh --workflow <f>   restrict to workflow file(s)
#   ./scripts/local_ci.sh --event push     simulate the push-triggered workflow
#   ./scripts/local_ci.sh --keep-going     do not stop at the first failure
#   ./scripts/local_ci.sh --json           machine-readable report
#   ./scripts/local_ci.sh -v               print the engine version and exit
#   ./scripts/local_ci.sh --help           show the runner's full options
#
# Engine pin: ZURAFFA_CI_VERSION defaults to ^1.5.7 (overridable). zci_engine_guard
# activates the pinned engine when the activated one does not satisfy it and
# fails with the remedy otherwise, so the gate never runs against a stranger.
#
# Exit status: the runner's own — 0 green, 1 failed, 4 inconclusive/timeout,
# 2 usage or engine-guard failure.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

# The engine pin: ^1.5.7 by default, overridable for local experimentation.
ZURAFFA_CI_VERSION="${ZURAFFA_CI_VERSION:=^1.5.7}"

# Source the canonical guard and refuse to run without a satisfying engine.
# shellcheck source=zci_engine.sh
. "$here/zci_engine.sh"
zci_engine_guard || exit 2

cd "$root"
# Execute the SAME globally activated engine the guard validated above.
# `dart run` would resolve the workspace dependency instead, so the gate would
# run an engine the guard never validated once that constraint is bumped
# outside the pin. `dart pub global run` runs the guarded engine.
exec dart pub global run zuraffa_ci:local_ci "$@"