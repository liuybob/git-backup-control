#!/usr/bin/env bash
# test-restore.sh - restore drill against fixture target (GitHub-only
# credentials path: no Codeup secret involved at all).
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
export GIT_BACKUP_RESTORE_DIR="$WORK/restore"
unset CODEUP_SSH_PRIVATE_KEY GH_TOKEN || true

PASS=0
FAIL=0
note() { echo "  [$1]   $2"; [ "$1" = ok ] && PASS=$((PASS+1)) || FAIL=$((FAIL+1)); }

echo "== test-restore: mirror prerequisite =="
if "$REPO_ROOT/scripts/mirror-project.sh" paos >/dev/null 2>&1; then
    note ok "mirror ok"
else
    note FAIL "mirror failed"
fi

echo "== test-restore: restore drill =="
if "$REPO_ROOT/scripts/restore-test.sh" paos >/dev/null 2>&1; then
    note ok "restore PASS (clone/branches/tags/root/fsck)"
else
    note FAIL "restore drill failed"
fi

echo "== test-restore: report generation =="
MJSON=$(ls -t "$REPORT_DIR"/mirror-paos-*.json | head -1)
VJSON=$(ls -t "$REPORT_DIR"/verify-paos-*.json 2>/dev/null | head -1 || true)
if [ -z "$VJSON" ]; then
    "$REPO_ROOT/scripts/verify-project.sh" paos >/dev/null 2>&1 || true
    VJSON=$(ls -t "$REPORT_DIR"/verify-paos-*.json | head -1)
fi
if OUT=$("$REPO_ROOT/scripts/report.sh" paos "$MJSON" "$VJSON"); then
    note ok "report pair generated"
    echo "$OUT" | sed 's/^/        /'
else
    note FAIL "report generation failed"
fi
RJSON=$(ls -t "$REPORT_DIR"/paos-*.json | head -1)
python3 - "$RJSON" <<'PY' && note=ok || note=FAIL
import json, sys
d = json.load(open(sys.argv[1]))
assert d["overall_status"] == "PASS", d["overall_status"]
assert d["mirror"]["status"] == "PASS"
assert d["verify"]["consistency_status"] == "PASS"
sys.exit(0)
PY
[ "$note" = ok ] && PASS=$((PASS+1)) || FAIL=$((FAIL+1))

echo "test-restore: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
