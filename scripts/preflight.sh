#!/usr/bin/env bash
# preflight.sh - static + environment checks before any mirror run.
# Read-only: touches nothing outside REPORT_DIR.
#
# Exit 0 = all hard checks pass (warnings allowed).
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}

FAILED=0
ok()   { echo "  [ok]   $*"; }
warn() { echo "  [warn] $*"; }
bad()  { echo "  [FAIL] $*"; FAILED=1; }

echo "== preflight: config validation =="
if "$LIB_DIR/config.py" validate "$CONFIG_DIR" >/dev/null 2>&1; then
    ok "projects.yml + policy.yml valid"
else
    "$LIB_DIR/config.py" validate "$CONFIG_DIR" 2>&1 | sed 's/^/        /'
    bad "config validation failed"
fi

echo "== preflight: script syntax =="
for sh in "$SCRIPT_DIR"/*.sh "$LIB_DIR"/*.sh; do
    if bash -n "$sh" 2>/dev/null; then ok "bash -n $(basename "$sh")";
    else bad "bash -n $(basename "$sh")"; fi
done
for py in "$LIB_DIR"/*.py; do
    if python3 -m py_compile "$py" 2>/dev/null; then
        ok "py_compile $(basename "$py")"
    else bad "py_compile $(basename "$py")"; fi
done

echo "== preflight: tools =="
command -v git >/dev/null && ok "git $(git --version | awk '{print $3}')" \
    || bad "git missing"
command -v python3 >/dev/null && ok "python3" || bad "python3 missing"
command -v curl >/dev/null && ok "curl" || bad "curl missing"
if command -v git-lfs >/dev/null; then ok "git-lfs $(git-lfs version \
    | awk '{print $3}')"; else warn "git-lfs missing (required only if a \
source repo uses LFS)"; fi

echo "== preflight: pinned host keys =="
KH="$CONFIG_DIR/known_hosts.codeup"
if [ -s "$KH" ] && grep -q '^codeup\.aliyun\.com ' "$KH"; then
    ok "known_hosts.codeup pinned ($(grep -c . "$KH") keys)"
else
    bad "known_hosts.codeup missing/empty/no codeup entry"
fi

echo "== preflight: policy sanity =="
ALLOW_FILE_SRC=$("$LIB_DIR/config.py" policy allow_file_sources "$CONFIG_DIR" \
    2>/dev/null || echo unknown)
ALLOW_FILE_TGT=$("$LIB_DIR/config.py" policy allow_file_targets "$CONFIG_DIR" \
    2>/dev/null || echo unknown)
if [ "$ALLOW_FILE_SRC" = true ] || [ "$ALLOW_FILE_TGT" = true ]; then
    if [ "${GIT_BACKUP_TEST_MODE:-0}" = "1" ]; then
        warn "file sources/targets allowed (test mode)"
    else
        bad "policy allows file sources/targets but GIT_BACKUP_TEST_MODE!=1"
    fi
else
    ok "file sources/targets disallowed (production posture)"
fi

echo "== preflight: secrets presence (values never read) =="
for var in CODEUP_SSH_PRIVATE_KEY GH_TOKEN GITHUB_BACKUP_OWNER; do
    if [ -n "${!var:-}" ]; then ok "$var is set"; else warn "$var not set"; fi
done

echo "== preflight: enabled projects =="
ENABLED=$("$LIB_DIR/config.py" list-enabled "$CONFIG_DIR" 2>/dev/null || true)
if [ -n "$ENABLED" ]; then
    echo "$ENABLED" | sed 's/^/        /'
else
    warn "no projects enabled (expected until POC passes)"
fi

if [ "$FAILED" -eq 1 ]; then
    echo "PREFLIGHT: FAIL" >&2
    exit 1
fi
echo "PREFLIGHT: PASS"
