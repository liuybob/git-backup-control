#!/usr/bin/env bash
# mirror-project.sh <project-id>
#
# One-shot Codeup -> GitHub mirror for a single project:
#   1. validate config + enabled flag + URL whitelists
#   2. fresh `git clone --mirror` from Codeup into an isolated temp dir
#      (no cached copies; full refs re-fetched every run)
#   3. LFS fetch --all (only if the repo uses LFS; else NOT_APPLICABLE)
#   4. connectivity fsck + secret-pattern scan (policy: report|fail)
#   5. target validation (API: private + owner + App installation;
#      empty-first-run rule; namespace shape check on non-empty targets)
#   6. push --prune ONLY +refs/heads/* and +refs/tags/* (refs/changes/*
#      and every other namespace is deliberately excluded)
#
# Exit: 0 ok, 1 failure, 2 skipped (disabled project)
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}
REPORT_DIR=${REPORT_DIR:-$REPO_ROOT/reports/out}
mkdir -p "$REPORT_DIR"

PROJECT_ID=${1:?usage: mirror-project.sh <project-id>}
TS=$(date -u +%Y-%m-%dT%H%M%SZ)
T0=$(date +%s)

# shellcheck source=lib/git-auth.sh
source "$LIB_DIR/git-auth.sh"

fail() { echo "MIRROR FAIL [$PROJECT_ID]: $*" >&2; exit 1; }
step() { echo "== [mirror:$PROJECT_ID] $* =="; }

"$LIB_DIR/config.py" validate "$CONFIG_DIR" >/dev/null 2>&1 \
    || fail "config validation failed"

if [ "$("$LIB_DIR/config.py" show "$PROJECT_ID" enabled "$CONFIG_DIR")" != "true" ]; then
    echo "SKIP [$PROJECT_ID]: project disabled" >&2
    exit 2
fi

SOURCE=$("$LIB_DIR/config.py" show "$PROJECT_ID" source "$CONFIG_DIR")
TARGET=$("$LIB_DIR/config.py" show "$PROJECT_ID" target "$CONFIG_DIR")
ALLOW_BRANCH_DEL=$("$LIB_DIR/config.py" policy allow_branch_deletion "$CONFIG_DIR")
ALLOW_TAG_DEL=$("$LIB_DIR/config.py" policy allow_tag_deletion "$CONFIG_DIR")
ALLOW_FORCE=$("$LIB_DIR/config.py" policy allow_force_update "$CONFIG_DIR")
REQUIRE_API=$("$LIB_DIR/config.py" policy require_api_validation "$CONFIG_DIR")
EMPTY_REQUIRED=$("$LIB_DIR/config.py" policy first_push_requires_empty_target "$CONFIG_DIR")
SCAN_MODE=$("$LIB_DIR/config.py" policy security_scan_mode "$CONFIG_DIR")

WORKROOT=${GIT_BACKUP_WORKROOT:-${TMPDIR:-/tmp}}
WORKDIR=$(mktemp -d "$WORKROOT/gb-mirror-${PROJECT_ID}-XXXXXX")
chmod 700 "$WORKDIR"
MIRROR="$WORKDIR/mirror.git"
cleanup() { ghttp_cleanup; rm -rf "$WORKDIR"; }
trap cleanup EXIT

gssh_init "$WORKDIR" "$SOURCE" || fail "ssh auth setup"
ghttp_init "$WORKDIR" "$TARGET" || fail "http auth setup"

step "fresh mirror clone from source"
git clone --mirror --quiet "$SOURCE" "$MIRROR" 2>&1 | sed 's/^/  /' \
    || fail "clone failed"

BRANCHES=$(git -C "$MIRROR" for-each-ref --format='%(refname)' refs/heads | wc -l)
TAGS=$(git -C "$MIRROR" for-each-ref --format='%(refname)' refs/tags | wc -l)
step "source has $BRANCHES branches, $TAGS tags"

LFS_USED=no
SUBMODULES=no
for ref in $(git -C "$MIRROR" for-each-ref --format='%(refname)' refs/heads); do
    if git -C "$MIRROR" show "$ref:.gitattributes" 2>/dev/null \
            | grep -q 'filter=lfs'; then
        LFS_USED=yes
    fi
    if git -C "$MIRROR" show "$ref:.gitmodules" 2>/dev/null | grep -q .; then
        SUBMODULES=yes
    fi
done

if [ "$LFS_USED" = yes ]; then
    command -v git-lfs >/dev/null 2>&1 \
        || fail "repo uses LFS but git-lfs is not installed"
    step "LFS detected: fetching all historical objects"
    git -C "$MIRROR" lfs fetch --all origin 2>&1 | sed 's/^/  lfs: /' \
        || fail "git lfs fetch --all failed"
fi

step "connectivity fsck on mirror"
git -C "$MIRROR" fsck --connectivity-only >/dev/null 2>&1 \
    || fail "fsck --connectivity-only failed"

step "secret-pattern scan (mode=$SCAN_MODE)"
SCAN_JSON="$WORKDIR/scan.json"
python3 "$LIB_DIR/secret_scan.py" --repo "$MIRROR" --json-out "$SCAN_JSON" 2>/dev/null
HIGH_COUNT=$(python3 -c "import json;print(json.load(open('$SCAN_JSON'))['high_confidence_count'])")
if [ "$SCAN_MODE" = "fail" ] && [ "$HIGH_COUNT" -gt 0 ]; then
    fail "security scan found $HIGH_COUNT high-confidence secret(s); push blocked (security_scan_mode=fail)"
fi
[ "$HIGH_COUNT" -gt 0 ] && echo "  note: $HIGH_COUNT high-confidence pattern hit(s) recorded in report"

if [ "$REQUIRE_API" = true ]; then
    step "target API validation"
    case "$TARGET" in
        https://github.com/*)
            OWNER_REPO=${TARGET#https://github.com/}
            OWNER_REPO=${OWNER_REPO%.git}
            HTTP_CODE=$(curl -sS -o "$WORKDIR/repo.json" -w '%{http_code}' \
                -H "Authorization: Bearer ${GH_TOKEN:-}" \
                -H "Accept: application/vnd.github+json" \
                "https://api.github.com/repos/$OWNER_REPO" 2>/dev/null || echo 000)
            [ "$HTTP_CODE" = "200" ] || fail "target repo API returned $HTTP_CODE (missing, or App not installed on it)"
            python3 - "$WORKDIR/repo.json" "$OWNER_REPO" <<'PY' || fail "target repo validation failed"
import json, sys
data = json.load(open(sys.argv[1]))
owner_repo = sys.argv[2]
expected_owner, expected_name = owner_repo.split("/", 1)
problems = []
if not data.get("private"):
    problems.append("target repo is NOT private")
if (data.get("owner") or {}).get("login", "").lower() != expected_owner.lower():
    problems.append("target repo owner mismatch")
if data.get("name", "").lower() != expected_name.lower():
    problems.append("target repo name mismatch")
for p in problems:
    print("  " + p, file=sys.stderr)
sys.exit(1 if problems else 0)
PY
            echo "  target is private, owned by $OWNER_REPO, reachable by App token"
            ;;
        *)
            fail "require_api_validation=true but target is not https://github.com"
            ;;
    esac
fi

step "target state check"
TGT_REFS=$(ggit ls-remote "$TARGET" 2>/dev/null) || fail "ls-remote on target failed"
FIRST_RUN=false
if [ -z "$TGT_REFS" ]; then
    FIRST_RUN=true
    echo "  target is empty -> first run"
else
    BAD_NS=$(printf '%s\n' "$TGT_REFS" | awk '{print $2}' \
        | grep -v -E '^refs/(heads|tags)/' | grep -v -x 'HEAD' || true)
    [ -z "$BAD_NS" ] || fail "target carries refs outside heads/tags: $BAD_NS"
    echo "  target non-empty, only heads/tags present -> incremental run"
    if [ "$EMPTY_REQUIRED" != "true" ]; then
        echo "  note: first_push_requires_empty_target disabled by policy"
    fi
fi

PRUNE_FLAG=""
if [ "$ALLOW_BRANCH_DEL" = true ] && [ "$ALLOW_TAG_DEL" = true ]; then
    PRUNE_FLAG="--prune"
fi
FORCE_PREFIX=""
if [ "$ALLOW_FORCE" = true ]; then
    FORCE_PREFIX="+"
fi

step "push heads+tags (prune='$PRUNE_FLAG' force='$ALLOW_FORCE'; refs/changes/* excluded by design)"
# shellcheck disable=SC2086
ggit -C "$MIRROR" push $PRUNE_FLAG "$TARGET" \
    "${FORCE_PREFIX}refs/heads/*:refs/heads/*" \
    "${FORCE_PREFIX}refs/tags/*:refs/tags/*" \
    || fail "push failed"

if [ "$LFS_USED" = yes ]; then
    step "LFS push --all"
    ggit -C "$MIRROR" lfs push --all "$TARGET" 2>&1 | sed 's/^/  lfs: /' \
        || fail "git lfs push failed"
fi

step "target default-branch alignment"
SRC_DEFAULT=$(git -C "$MIRROR" symbolic-ref HEAD || true)
if [ -n "$SRC_DEFAULT" ]; then
    case "$TARGET" in
        file://*|/*)
            # local bare target: fix a dangling/mismatched HEAD directly
            git -C "${TARGET#file://}" symbolic-ref HEAD "$SRC_DEFAULT" \
                2>/dev/null || true
            ;;
        *)
            # remote target: GitHub sets the default branch on first push
            # of an empty repo; we cannot PATCH it (App has no Administration
            # permission by design) -- record and let verify check it.
            T_HEAD=$(ggit ls-remote --symref "$TARGET" HEAD 2>/dev/null \
                | awk '$1 == "ref:" {print $2}' | head -1)
            if [ -n "$T_HEAD" ] && [ "$T_HEAD" != "$SRC_DEFAULT" ]; then
                echo "  note: target HEAD=$T_HEAD differs from source default=$SRC_DEFAULT (verify will flag)"
            fi
            ;;
    esac
fi

T1=$(date +%s)
DURATION=$((T1 - T0))
SCAN_SUMMARY=$(python3 -c "
import json
d = json.load(open('$SCAN_JSON'))
print(json.dumps({'scanned': d['scanned'],
                  'high_confidence_count': d['high_confidence_count'],
                  'low_confidence_count': len(d['findings']) - d['high_confidence_count']}))
")
RESULT="$REPORT_DIR/mirror-$PROJECT_ID-$TS.json"
python3 - "$RESULT" "$PROJECT_ID" "$TS" "$SOURCE" "$TARGET" \
    "$FIRST_RUN" "$BRANCHES" "$TAGS" "$LFS_USED" "$SUBMODULES" \
    "$SCAN_MODE" "$SCAN_SUMMARY" "$DURATION" <<'PY'
import hashlib, json, sys
(out, pid, ts, source, target, first, branches, tags, lfs, submods,
 scan_mode, scan_summary, duration) = sys.argv[1:14]
payload = {
    "type": "mirror",
    "project_id": pid,
    "backup_time_utc": ts,
    "source_url_fingerprint": hashlib.sha256(source.encode()).hexdigest()[:16],
    "target_fingerprint": hashlib.sha256(target.encode()).hexdigest()[:16],
    "first_run": first == "true",
    "source_branch_count": int(branches),
    "source_tag_count": int(tags),
    "lfs": lfs,
    "submodules": submods,
    "security_scan_mode": scan_mode,
    "security_scan": json.loads(scan_summary),
    "duration_seconds": int(duration),
    "status": "PASS",
}
with open(out, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, ensure_ascii=False, indent=2)
PY

echo "MIRROR PASS [$PROJECT_ID] first_run=$FIRST_RUN branches=$BRANCHES tags=$TAGS lfs=$LFS_USED submodules=$SUBMODULES scan_high=$HIGH_COUNT (${DURATION}s)"
echo "result: $RESULT"
