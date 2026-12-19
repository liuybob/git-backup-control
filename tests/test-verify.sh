#!/usr/bin/env bash
# test-verify.sh - SHA reconciliation tests: PASS case, mismatch case,
# unexpected-ref case.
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

echo "== test-verify: fresh mirror then verify PASS =="
"$REPO_ROOT/scripts/mirror-project.sh" paos >/dev/null 2>&1 \
    || { note FAIL "mirror prerequisite failed"; }

if "$REPO_ROOT/scripts/verify-project.sh" paos >/dev/null 2>&1; then
    note ok "verify PASS on consistent target"
else
    note FAIL "verify did not pass on consistent target"
    "$REPO_ROOT/scripts/verify-project.sh" paos || true
fi

echo "== test-verify: tampered branch SHA -> FAIL =="
OTHER=$(git -C "$WORK/src-a.git" rev-parse refs/tags/lw)
git -C "$WORK/tgt-a.git" update-ref refs/heads/main "$OTHER"
if "$REPO_ROOT/scripts/verify-project.sh" paos >/dev/null 2>&1; then
    note FAIL "verify passed despite sha tamper"
else
    rc=$?
    [ "$rc" -eq 1 ] && note ok "verify FAIL(1) on sha tamper" \
        || note FAIL "verify returned $rc (expected 1)"
fi

echo "== test-verify: unexpected extra ref -> FAIL =="
git -C "$WORK/tgt-a.git" update-ref refs/heads/main \
    "$(git -C "$WORK/src-a.git" rev-parse refs/heads/main)"
EXTRA=$(git -C "$WORK/tgt-a.git" rev-parse refs/heads/main)
git -C "$WORK/tgt-a.git" update-ref refs/heads/rogue "$EXTRA"
if "$REPO_ROOT/scripts/verify-project.sh" paos >/dev/null 2>&1; then
    note FAIL "verify passed despite unexpected ref"
else
    rc=$?
    [ "$rc" -eq 1 ] && note ok "verify FAIL(1) on unexpected ref" \
        || note FAIL "verify returned $rc (expected 1)"
fi

echo "== test-verify: result JSON fields =="
VJSON=$(ls -t "$REPORT_DIR"/verify-paos-*.json | head -1)
python3 - "$VJSON" <<'PY' && echo "  [ok]   json fields present" && exit_code=0 \
    || echo "  [FAIL] json fields missing"
import json, sys
d = json.load(open(sys.argv[1]))
need = ["project_id", "backup_time_utc", "source_url_fingerprint",
        "source_branch_count", "target_branch_count", "source_tag_count",
        "target_tag_count", "source_refs_sha256", "target_refs_sha256",
        "consistency_status", "default_branch"]
missing = [k for k in need if k not in d]
assert not missing, f"missing: {missing}"
assert d["consistency_status"] == "FAIL"
sys.exit(0)
PY
[ "$exit_code" = 0 ] && PASS=$((PASS+1)) || FAIL=$((FAIL+1))

echo "test-verify: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
