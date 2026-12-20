#!/usr/bin/env bash
# diagnose.sh <project-id> - non-fatal connectivity/auth probe run before
# the mirror step in CI. Prints PASS/FAIL per check with timings; never
# prints secrets. Exits 0 always (results are informational).
set -uo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}

PROJECT_ID=${1:?usage: diagnose.sh <project-id>}
source "$LIB_DIR/git-auth.sh"

say() { echo "[diagnose:$PROJECT_ID] $*"; }

"$LIB_DIR/config.py" validate "$CONFIG_DIR" >/dev/null 2>&1 \
    || { say "CONFIG INVALID"; exit 0; }
SOURCE=$("$LIB_DIR/config.py" show "$PROJECT_ID" source "$CONFIG_DIR" 2>/dev/null || true)
[ -n "$SOURCE" ] || { say "no source (placeholder?)"; exit 0; }
TARGET=$("$LIB_DIR/config.py" show "$PROJECT_ID" target "$CONFIG_DIR" 2>/dev/null || true)

WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/gb-diag-XXXXXX")
trap 'ghttp_cleanup; rm -rf "$WORKDIR"' EXIT
gssh_init "$WORKDIR" "$SOURCE" || { say "SSH SETUP FAIL (key env/known_hosts)"; exit 0; }
ghttp_init "$WORKDIR" "$TARGET" || true

say "1/4 ssh banner to codeup (expect 'Welcome to Codeup' or auth-denied text; rc!=0 is normal for git hosts)"
timeout 45 ssh -o BatchMode=yes -o ConnectTimeout=30 \
    ${GIT_SSH_COMMAND#ssh } git@codeup.aliyun.com 2>&1 | head -2 \
    || true

say "2/4 ls-remote source (Codeup reachability + key auth + whitelist)"
T0=$(date +%s)
if timeout 120 git ls-remote "$SOURCE" > "$WORKDIR/src.txt" 2>"$WORKDIR/src.err"; then
    say "    PASS: $(wc -l < "$WORKDIR/src.txt") refs in $(( $(date +%s) - T0 ))s, HEAD: $(head -1 "$WORKDIR/src.txt" | cut -c1-12)"
else
    say "    FAIL after $(( $(date +%s) - T0 ))s:"; sed 's/^/      /' "$WORKDIR/src.err" | head -6
fi

if [ -n "$TARGET" ] && [ -n "${GH_TOKEN:-}" ]; then
    say "3/4 target repo API (private/owner/installation via App token)"
    OWNER_REPO=${TARGET#https://github.com/}; OWNER_REPO=${OWNER_REPO%.git}
    CODE=$(timeout 30 curl -s -o "$WORKDIR/api.json" -w '%{http_code}' \
        -H "Authorization: Bearer $GH_TOKEN" \
        -H "Accept: application/vnd.github+json" \
        "https://api.github.com/repos/$OWNER_REPO" || echo 000)
    if [ "$CODE" = "200" ]; then
        say "    PASS: $OWNER_REPO visible to App token (private=$(python3 -c "import json;print(json.load(open('$WORKDIR/api.json')).get('private'))"))"
    else
        say "    FAIL: HTTP $CODE for $OWNER_REPO"
        head -c 300 "$WORKDIR/api.json" | sed 's/^/      /'
    fi
    say "4/4 ls-remote target (push path)"
    # ggit is a shell function (unusable under timeout) - inline the same
    # credential-helper invocation it applies
    if timeout 60 env CRED="$CRED_FILE" TGT="$TARGET" bash -c \
        'git -c "credential.helper=" -c "credential.helper=store --file=$CRED" ls-remote "$TGT"' \
        > "$WORKDIR/tgt.txt" 2>"$WORKDIR/tgt.err"; then
        say "    PASS: $(wc -l < "$WORKDIR/tgt.txt") refs"
    else
        say "    FAIL:"; sed 's/^/      /' "$WORKDIR/tgt.err" | head -4
    fi
else
    say "3/4 skipped (no GH_TOKEN or target)"
    say "4/4 skipped"
fi
say "diagnosis done"
exit 0
