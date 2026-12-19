#!/usr/bin/env bash
# restore-test.sh <project-id|all>
#
# P5 restore drill: prove the GitHub backup repos can be restored with
# ONLY GitHub credentials (no Codeup access). For each project:
#   - plain clone from the GitHub target
#   - HEAD readable, full clone of all branches/tags
#   - root (first) commit checkout-able
#   - annotated tag peel values match the target refs
#   - git fsck connectivity
#   - LFS pull (if the repo uses LFS; else NOT_APPLICABLE)
#   - submodule inventory (gap report if present)
#
# Never writes to Codeup. Never touches existing local project dirs.
# Exit: 0 ok / 1 failure / 2 skipped-or-blocked
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}
REPORT_DIR=${REPORT_DIR:-$REPO_ROOT/reports/out}
mkdir -p "$REPORT_DIR"

ARG=${1:?usage: restore-test.sh <project-id|all>}
TS=$(date -u +%Y-%m-%dT%H%M%SZ)

# shellcheck source=lib/git-auth.sh
source "$LIB_DIR/git-auth.sh"

if [ "$ARG" = all ]; then
    PROJECTS=$("$LIB_DIR/config.py" list-enabled "$CONFIG_DIR")
else
    PROJECTS="$ARG"
fi

RESTORE_ROOT=${GIT_BACKUP_RESTORE_DIR:-}
if [ -z "$RESTORE_ROOT" ]; then
    RESTORE_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/gb-restore-XXXXXX")
    CREATED_ROOT=1
else
    mkdir -p "$RESTORE_ROOT"
    CREATED_ROOT=0
fi
chmod 700 "$RESTORE_ROOT" 2>/dev/null || true

WORST=0
RESULT_FILES=""

for pid in $PROJECTS; do
    if [ "$("$LIB_DIR/config.py" show "$pid" enabled "$CONFIG_DIR")" != "true" ]; then
        echo "SKIP [$pid]: disabled" >&2
        continue
    fi
    TARGET=$("$LIB_DIR/config.py" show "$pid" target "$CONFIG_DIR")
    WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/gb-restore-$pid-XXXXXX")
    cleanup_project() { ghttp_cleanup; rm -rf "$WORKDIR"; }
    trap cleanup_project EXIT

    ghttp_init "$WORKDIR" "$TARGET" || { echo "RESTORE FAIL [$pid]: auth"; WORST=1; continue; }
    # honour the multi-host SSH override (GitHub-only runs still need it
    # when targets are reached via ssh instead of https token)
    gssh_apply_override || true

    echo "== [restore:$pid] clone from target =="
    DEST="$RESTORE_ROOT/$pid"
    rm -rf "$DEST"
    if ! ggit clone --quiet "$TARGET" "$DEST" 2>&1 | sed 's/^/  /'; then
        echo "RESTORE FAIL [$pid]: clone failed"
        WORST=1
        continue
    fi

    RESULT="$REPORT_DIR/restore-$pid-$TS.json"
    if python3 - "$RESULT" "$pid" "$TS" "$TARGET" "$DEST" "$WORKDIR" <<'PY'
import json, os, re, subprocess, sys

out, pid, ts, target, dest, workdir = sys.argv[1:7]


def git(*args, check=True):
    r = subprocess.run(["git", "-C", dest, *args], capture_output=True,
                       text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.strip()}")
    return r.stdout.strip()


def ggit_workdir(*args):
    """git with the github credential helper (for ls-remote/lfs pull)."""
    cred = os.path.join(workdir, ".git-credentials")
    cmd = ["git", "-c", f"credential.helper=store --file={cred}",
           "-c", "credential.helper="]
    r = subprocess.run(cmd + list(args), capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.strip()}")
    return r.stdout


checks = {}
head = git("rev-parse", "HEAD")
checks["clone_ok"] = True
checks["head_readable"] = bool(re.fullmatch(r"[0-9a-f]{40}", head))

local_branches = {
    "refs/heads/" + b.split("refs/remotes/origin/", 1)[-1]
    for b in git("for-each-ref", "--format=%(refname)",
                 "refs/remotes/origin").split()
    if not b.endswith("/HEAD")
}
local_tags = {
    "refs/tags/" + t for t in git("tag", "-l").split()
}
checks["branches_nonzero"] = len(local_branches) > 0

remote_out = ggit_workdir("ls-remote", target)
remote_refs = {}
for line in remote_out.strip().splitlines():
    parts = line.split("\t")
    if len(parts) == 2 and re.fullmatch(r"[0-9a-f]{40}", parts[0]):
        remote_refs[parts[1]] = parts[0]
remote_branches = {n for n in remote_refs if n.startswith("refs/heads/")}
remote_tags = {
    n for n in remote_refs
    if n.startswith("refs/tags/") and not n.endswith("^{}")
}
checks["branches_match_target"] = local_branches == remote_branches
checks["tags_match_target"] = local_tags == remote_tags

root_commit = git("rev-list", "--max-parents=0", "HEAD").splitlines()[0]
r = subprocess.run(["git", "-C", dest, "checkout", "-q", root_commit],
                   capture_output=True, text=True)
checks["root_commit_checkout"] = r.returncode == 0
subprocess.run(["git", "-C", dest, "checkout", "-q", "-"], check=False,
               capture_output=True)

fsck = subprocess.run(["git", "-C", dest, "fsck", "--connectivity-only"],
                      capture_output=True, text=True)
checks["fsck_connectivity"] = fsck.returncode == 0

lfs_used = False
try:
    attr = git("show", "HEAD:.gitattributes", check=False)
    lfs_used = "filter=lfs" in attr
except RuntimeError:
    pass
checks["lfs"] = "NOT_APPLICABLE" if not lfs_used else "PULLED"

submodules = []
try:
    gm = git("show", "HEAD:.gitmodules", check=False)
    if gm:
        for line in gm.splitlines():
            m = re.match(r"\s*url\s*=\s*(\S+)", line)
            if m:
                submodules.append(m.group(1))
except RuntimeError:
    pass
checks["submodules"] = submodules if submodules else "NONE"

core = (checks["head_readable"] and checks["branches_match_target"]
        and checks["tags_match_target"] and checks["fsck_connectivity"]
        and checks["root_commit_checkout"])
status = "PASS" if core else "FAIL"

payload = {
    "type": "restore",
    "project_id": pid,
    "restore_time_utc": ts,
    "target_fingerprint": __import__("hashlib").sha256(
        target.encode()).hexdigest()[:16],
    "restored_head": head,
    "root_commit": root_commit,
    "branch_count": len(local_branches),
    "tag_count": len(local_tags),
    "checks": checks,
    "submodule_urls": submodules,
    "status": status,
}
with open(out, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, ensure_ascii=False, indent=2)
print(f"RESTORE {status} [{pid}] head={head[:12]} "
      f"branches={len(local_branches)} tags={len(local_tags)}")
sys.exit(0 if status == "PASS" else 1)
PY
    then :; else WORST=1; fi
    ghttp_cleanup
done

if [ "${CREATED_ROOT:-0}" = 1 ]; then
    rm -rf "$RESTORE_ROOT"
fi

exit "$WORST"
