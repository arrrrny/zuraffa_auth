#!/bin/bash
set -e
# Publishes all packages in dependency order (platform interface first: the
# app package depends on it, and the federated adapters depend on both).
# Needs flutter/dart on PATH.

GREEN='\033[0;32m'; BLUE='\033[0;34m'; RED='\033[0;31m'; NC='\033[0m'

PACKAGES_IN_ORDER=("zuraffa_auth_platform_interface" "zuraffa_auth" "zuraffa_auth_android" "zuraffa_auth_ios" "zuraffa_auth_macos" "zuraffa_auth_firebase")
ROOT_DIR="$(cd "$(dirname "$0")/.." >/dev/null 2>&1; pwd -P)"

for pkg in "${PACKAGES_IN_ORDER[@]}"; do
    version=$(grep "^version:" "$ROOT_DIR/packages/$pkg/pubspec.yaml" | sed 's/version: //' | tr -d '[:space:]')
    echo -e "${BLUE}=== Publishing $pkg $version ===${NC}"

    if curl -s "https://pub.dev/api/packages/$pkg" | grep -q "\"$version\""; then
        echo -e "${RED}$pkg $version is already on pub.dev - nothing to do.${NC}"; continue
    fi

    cd "$ROOT_DIR/packages/$pkg"
    # --dry-run exits non-zero on warnings too (#19); only validation ERRORS
    # abort the release. A stale per-package CHANGELOG is the most common
    # warning and must not block the run.
    DRY_OUT=$(dart pub publish --dry-run 2>&1) || true
    echo "$DRY_OUT" | tail -4 | sed 's/^/    /'
    if echo "$DRY_OUT" | grep -qE "Package has [0-9]+ error|[0-9]+ errors?\.?$"; then
        echo -e "${RED}Dry-run failed for $pkg (validation errors)${NC}"; exit 1
    fi
    dart pub publish --force || { echo -e "${RED}Publish failed for $pkg${NC}"; exit 1; }

    # Wait for propagation before the dependents publish.
    for i in $(seq 1 30); do
        curl -s "https://pub.dev/api/packages/$pkg" | grep -q "\"$version\"" && break
        sleep 10
    done
done
echo -e "${GREEN}All packages published.${NC}"
