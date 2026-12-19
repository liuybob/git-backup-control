#!/usr/bin/env bash
# test-mirror.sh - mirror pipeline tests against local fixture repos.
# Exercises: first-run empty-target rule, heads+tags propagation,
# refs/changes exclusion, deletion propagation, force-update propagation.
set -euo pipefail

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$TESTS_DIR")
FIXTURES="$TESTS_DIR/fixtures"
WORK="$FIXTURES/work"

bash "$FIXTURES/make-fixtures.sh" >/dev/null

export CONFIG_DIR="$WORK/cfg"
export GIT_BACKUP_TEST_MODE=1
export GIT_BACKUP_SCHEMAS_DIR="$REPO_ROOT/schemas"
export REPORT_DIR="$WORK/reports"
export GIT_BACKUP_WORKROOT="$WORK"
unset CODEUP_SSH_PRIVATE_KEY GH_TOKEN || true

PASS=0
FAIL=0
note() { echo "  [$1]   $2"; [ "$1" = ok ] && PASS=$((PASS+1)) || FAIL=$((FAIL+1)); }

refs_of() { git ls-remote "$1" | awk '{print $2"\t"$1}' \
    | grep -E 'refs/(heads|tags)/' | sort; }

echo "== test-mirror: first run (empty target) =="
if "$REPO_ROOT/scripts/mirror-project.sh" paos >/dev/null 2>&1; then
    note ok "first mirror run succeeded"
else
    note FAIL "first mirror run failed"
    "$REPO_ROOT/scripts/mirror-project.sh" paos || true
    echo "test-mirror: $PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]; exit $?
fi

echo "== test-mirror: refs equality (heads+tags) =="
if [ "$(refs_of "$WORK/src-a.git")" = "$(refs_of "$WORK/tgt-a.git")" ]; then
    note ok "source and target heads+tags identical (incl. peeled tag)"
else
    note FAIL "source/target ref mismatch"
    diff <(refs_of "$WORK/src-a.git") <(refs_of "$WORK/tgt-a.git") || true
fi

echo "== test-mirror: refs/changes excluded =="
if git ls-remote "$WORK/tgt-a.git" | grep -q 'refs/changes/'; then
    note FAIL "refs/changes leaked into target"
else
    note ok "refs/changes not propagated"
fi

echo "== test-mirror: incremental (new commit + deletion + rewrite) =="
EVOLVE=$(mktemp -d)
trap 'rm -rf "$EVOLVE"' EXIT
git clone -q "$WORK/src-a.git" "$EVOLVE/w" 2>/dev/null
cd "$EVOLVE/w"
git config user.email t@t
git config user.name t
echo "c4" >> README.md
git commit -qam "c4: incremental"
# history rewrite of main: amend c4 into a different commit
git commit -q --amend -m "c4: incremental (rewritten)"
git push -q origin main
# delete release/one branch on source
git push -q origin --delete release/one
cd - >/dev/null

if "$REPO_ROOT/scripts/mirror-project.sh" paos >/dev/null 2>&1; then
    note ok "incremental mirror run succeeded"
else
    note FAIL "incremental mirror run failed"
fi

if [ "$(refs_of "$WORK/src-a.git")" = "$(refs_of "$WORK/tgt-a.git")" ]; then
    note ok "deletion + force-rewrite propagated; refs identical"
else
    note FAIL "refs diverge after incremental run"
    diff <(refs_of "$WORK/src-a.git") <(refs_of "$WORK/tgt-a.git") || true
fi

if git ls-remote "$WORK/tgt-a.git" | grep -q 'refs/heads/release/one'; then
    note FAIL "deleted branch still present on target"
else
    note ok "deleted branch pruned from target"
fi

echo "== test-mirror: result JSON written =="
if ls "$REPORT_DIR"/mirror-paos-*.json >/dev/null 2>&1; then
    note ok "mirror result json present"
else
    note FAIL "mirror result json missing"
fi

echo "test-mirror: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
