#!/usr/bin/env bash
# run-all.sh - run the full local test suite (fixture-based, offline).
set -uo pipefail

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORST=0
for t in test-config.sh test-mirror.sh test-verify.sh test-restore.sh; do
    echo
    echo "========================================="
    echo "  $t"
    echo "========================================="
    if bash "$TESTS_DIR/$t"; then
        echo "  -> $t PASSED"
    else
        echo "  -> $t FAILED"
        WORST=1
    fi
done
echo
[ "$WORST" -eq 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED"
exit "$WORST"
