#!/usr/bin/env bash
# Runs every quality gate and prints PASS/FAIL per step. Exits non-zero if any step fails
set -uo pipefail
cd "$(dirname "$0")"
failed=0
step() {
    local name = $1
    shift
    if "$@" > /dev/null 2>&1; then
        printf 'PASS %s\n' "$name"
    else
        printf 'FAIL %s\n' "$name"
        "$@" 2>&1 | sed 's/^/    /'
        failed=1
    fi
}

step 'cargo fmt --check' cargo fmt --all -- --check
step 'cargo clippy -D warnings' cargo clippy --workspace --all-targets -- -D warnings
step 'cargo test' cargo test --workspace
no_external_deps() {
    ! cargo tree --workspace --prefix none --offline | grep -qvE '^(caskdb-|$)'
}
step 'no external dependencies' no_external_deps
exit "$failed"