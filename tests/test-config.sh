#!/usr/bin/env bash
# test-config.sh - config engine validation tests.
set -euo pipefail

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$TESTS_DIR")
LIB="$REPO_ROOT/scripts/lib/config.py"
FIXTURES="$TESTS_DIR/fixtures"
WORK="$FIXTURES/work"

export GIT_BACKUP_SCHEMAS_DIR="$REPO_ROOT/schemas"

bash "$FIXTURES/make-fixtures.sh" >/dev/null

PASS=0
FAIL=0
check() { # check <desc> <expected-rc> <cmd...>
    local desc="$1" want="$2"
    shift 2
    if "$@" >/dev/null 2>&1; then rc=0; else rc=$?; fi
    if [ "$rc" -eq "$want" ]; then
        echo "  [ok]   $desc (rc=$rc)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $desc: expected rc=$want got $rc"
        FAIL=$((FAIL + 1))
    fi
}

echo "== test-config: valid fixture config =="
check "generated fixture config validates" 0 \
    python3 "$LIB" validate "$WORK/cfg"
check "list shows paos" 0 python3 "$LIB" list "$WORK/cfg"
[ "$(python3 "$LIB" list-enabled "$WORK/cfg")" = paos ] \
    && echo "  [ok]   enabled list" && PASS=$((PASS + 1)) \
    || { echo "  [FAIL] enabled list"; FAIL=$((FAIL + 1)); }
[ "$(python3 "$LIB" show paos target "$WORK/cfg")" = "file://$WORK/tgt-a.git" ] \
    && echo "  [ok]   file target resolution" && PASS=$((PASS + 1)) \
    || { echo "  [FAIL] file target resolution"; FAIL=$((FAIL + 1)); }

echo "== test-config: production config (placeholder posture) =="
check "production config validates" 0 \
    python3 "$LIB" validate "$REPO_ROOT/config"

echo "== test-config: ggit credential-helper ordering (regression) =="
source "$REPO_ROOT/scripts/lib/git-auth.sh"
CRED_FILE="/tmp/gb-test-cred"
HELPERS=$(CRED_FILE="$CRED_FILE" ggit config --get-all credential.helper 2>/dev/null || true)
if echo "$HELPERS" | grep -q "store --file=$CRED_FILE"; then
    echo "  [ok]   ggit applies store helper after reset"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] ggit helper list wrong: $HELPERS"
    FAIL=$((FAIL + 1))
fi

echo "== test-config: report.sh default output dir stays inside repo =="
source "$REPO_ROOT/scripts/lib/git-auth.sh"
RB_TMP=$(mktemp -d)
MJSON=$(ls -t "$WORK/reports"/mirror-paos-*.json 2>/dev/null | head -1 || true)
if [ -z "$MJSON" ]; then
    bash "$FIXTURES/make-fixtures.sh" >/dev/null
    export CONFIG_DIR="$WORK/cfg" GIT_BACKUP_TEST_MODE=1 \
        GIT_BACKUP_SCHEMAS_DIR="$REPO_ROOT/schemas" \
        REPORT_DIR="$WORK/reports" GIT_BACKUP_WORKROOT="$WORK"
    "$REPO_ROOT/scripts/mirror-project.sh" paos >/dev/null 2>&1 || true
    "$REPO_ROOT/scripts/verify-project.sh" paos >/dev/null 2>&1 || true
    MJSON=$(ls -t "$WORK/reports"/mirror-paos-*.json | head -1)
fi
VJSON=$(ls -t "$WORK/reports"/verify-paos-*.json | head -1)
if (unset REPORT_DIR && "$REPO_ROOT/scripts/report.sh" paos "$MJSON" "$VJSON" >/dev/null 2>&1); then
    if ls "$REPO_ROOT"/reports/out/paos-*.json >/dev/null 2>&1; then
        echo "  [ok]   report.sh default dir = repo reports/out"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] report wrote outside repo"
        FAIL=$((FAIL + 1))
    fi
else
    echo "  [FAIL] report.sh failed without REPORT_DIR"
    FAIL=$((FAIL + 1))
fi

echo "== test-config: rejection cases =="
mkvar() { # mkvar <name> -> copies fixture cfg to $WORK/var-<name>, echo dir
    local d="$WORK/var-$1"
    rm -rf "$d" && mkdir -p "$d"
    cp "$WORK/cfg/projects.yml" "$WORK/cfg/policy.yml" "$d/"
    echo "$d"
}

D=$(mkvar bad-id)
python3 - "$D" <<'PY'
import re, sys
p = sys.argv[1] + "/projects.yml"
s = open(p).read().replace("id: paos", "id: evil")
open(p, "w").write(s)
PY
check "unknown project id rejected by schema" 1 python3 "$LIB" validate "$D"

D=$(mkvar bad-target)
sed -i 's|target_repo: file://.*|target_repo: wrong-name|' "$D/projects.yml"
check "non-matching target_repo rejected" 1 python3 "$LIB" validate "$D"

D=$(mkvar placeholder-enabled)
sed -i 's|source: file://.*|source: PLACEHOLDER-UNVERIFIED|' "$D/projects.yml"
check "placeholder source + enabled rejected" 1 \
    python3 "$LIB" validate "$D"

D=$(mkvar placeholder-disabled-ok)
sed -i 's|source: file://.*|source: PLACEHOLDER-UNVERIFIED|; s|enabled: true|enabled: false|' \
    "$D/projects.yml"
check "placeholder source + disabled accepted" 0 \
    python3 "$LIB" validate "$D"

D=$(mkvar file-target-prod-policy)
sed -i 's|source: file://.*|source: git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb.git|' \
    "$D/projects.yml"
sed -i 's|allow_file_targets: true|allow_file_targets: false|; s|allow_file_sources: true|allow_file_sources: false|' \
    "$D/policy.yml"
check "file target under production policy rejected" 1 \
    python3 "$LIB" validate "$D"

D=$(mkvar bad-source-host)
sed -i 's|source: file://.*|source: git@evil.example.com:634e78d90e55ca7465983587/x.git|' \
    "$D/projects.yml"
check "non-whitelisted source host rejected" 1 \
    python3 "$LIB" validate "$D"

echo "test-config: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
