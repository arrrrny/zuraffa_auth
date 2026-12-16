#!/bin/bash
set -e
# Checks every published member's api.txt golden with the api_summary CLI.
# The workspace root is not a published package and has no api.txt of its own,
# so the check runs once per member.

GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'
ROOT_DIR="$(cd "$(dirname "$0")/.." >/dev/null 2>&1; pwd -P)"
cd "$ROOT_DIR"

PACKAGES=(
    "zuraffa_auth_platform_interface"
    "zuraffa_auth"
    "zuraffa_auth_android"
    "zuraffa_auth_ios"
    "zuraffa_auth_macos"
    "zuraffa_auth_firebase"
)

for pkg in "${PACKAGES[@]}"; do
    echo -e "${BLUE}=== api_summary --check: $pkg ===${NC}"
    dart run api_summary --package-path "packages/$pkg" --check
done
echo -e "${GREEN}All API goldens match.${NC}"
