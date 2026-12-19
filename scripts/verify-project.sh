#!/usr/bin/env bash
# verify-project.sh <project-id>
#
# SHA reconciliation between Codeup source and GitHub target, based on
# ls-remote only (no clone). Compares branch/tag names, SHAs, peeled
# annotated tags, default branch presence, and detects unexpected extra
# refs on the target.
#
# Exit: 0 PASS, 1 FAIL, 2 BLOCKED (auth/connectivity)
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}
REPORT_DIR=${REPORT_DIR:-$REPO_ROOT/reports/out}
mkdir -p "$REPORT_DIR"

PROJECT_ID=${1:?usage: verify-project.sh <project-id>}
TS=$(date -u +%Y-%m-%dT%H%M%SZ)

# shellcheck source=lib/git-auth.sh
source "$LIB_DIR/git-auth.sh"

blocked() { echo "VERIFY BLOCKED [$PROJECT_ID]: $*" >&2; exit 2; }

"$LIB_DIR/config.py" validate "$CONFIG_DIR" >/dev/null 2>&1 \
    || blocked "config validation failed"

if [ "$("$LIB_DIR/config.py" show "$PROJECT_ID" enabled "$CONFIG_DIR")" != "true" ]; then
    echo "SKIP [$PROJECT_ID]: project disabled" >&2
    exit 2
fi

SOURCE=$("$LIB_DIR/config.py" show "$PROJECT_ID" source "$CONFIG_DIR")
TARGET=$("$LIB_DIR/config.py" show "$PROJECT_ID" target "$CONFIG_DIR")

WORKROOT=${GIT_BACKUP_WORKROOT:-${TMPDIR:-/tmp}}
WORKDIR=$(mktemp -d "$WORKROOT/gb-verify-${PROJECT_ID}-XXXXXX")
chmod 700 "$WORKDIR"
cleanup() { ghttp_cleanup; rm -rf "$WORKDIR"; }
trap cleanup EXIT

gssh_init "$WORKDIR" "$SOURCE" || blocked "ssh auth setup"
ghttp_init "$WORKDIR" "$TARGET" || blocked "http auth setup"

if ! git ls-remote --symref "$SOURCE" > "$WORKDIR/src-refs.txt" 2>/dev/null; then
    blocked "ls-remote on source failed"
fi
if ! ggit ls-remote --symref "$TARGET" > "$WORKDIR/tgt-refs.txt" 2>/dev/null; then
    blocked "ls-remote on target failed"
fi

RESULT="$REPORT_DIR/verify-$PROJECT_ID-$TS.json"
python3 - "$RESULT" "$PROJECT_ID" "$TS" "$SOURCE" "$TARGET" \
    "$WORKDIR/src-refs.txt" "$WORKDIR/tgt-refs.txt" <<'PY'
import hashlib, json, re, sys

(out, pid, ts, source, target, src_file, tgt_file) = sys.argv[1:8]


def parse(path, symref=False):
    refs, default_branch = {}, None
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.rstrip("\n")
            m = re.match(r"^ref: (refs/heads/\S+)\tHEAD$", line)
            if m:
                default_branch = m.group(1)
                continue
            mm = re.match(r"^([0-9a-f]{40})\t(\S+)$", line)
            if mm:
                refs[mm.group(2)] = mm.group(1)
    return refs, default_branch


src_all, src_default = parse(src_file)
tgt_all, tgt_default = parse(tgt_file)

def namespace(refs):
    out = {}
    for name, sha in refs.items():
        if name.startswith("refs/heads/") or name.startswith("refs/tags/"):
            out[name] = sha
    return out

src, tgt = namespace(src_all), namespace(tgt_all)
src_other = set(src_all) - set(src)
tgt_other_ns = sorted(
    n for n in set(tgt_all) - set(tgt)
    if n != "HEAD" and not n.startswith("refs/pull/")
)

def digest(refs):
    canon = "".join(f"{n}\t{s}\n" for n, s in sorted(refs.items()))
    return hashlib.sha256(canon.encode()).hexdigest()

src_branches = {n: s for n, s in src.items() if n.startswith("refs/heads/")}
tgt_branches = {n: s for n, s in tgt.items() if n.startswith("refs/heads/")}
src_tags = {n: s for n, s in src.items() if n.startswith("refs/tags/")}
tgt_tags = {n: s for n, s in tgt.items() if n.startswith("refs/tags/")}

missing = sorted(set(src) - set(tgt))
unexpected = sorted(set(tgt) - set(src))
mismatched = sorted(n for n in set(src) & set(tgt) if src[n] != tgt[n])

default_ok = bool(
    src_default and src_default in src and src_default in tgt
    and src.get(src_default) == tgt.get(src_default)
    and tgt_default == src_default
)

conditions = {
    "all_expected_branches_and_tags_exist": not missing,
    "all_shas_match": not mismatched,
    "no_unexpected_target_refs": not unexpected,
    "default_branch_present_on_both_sides": default_ok,
    "branch_count_match": len(src_branches) == len(tgt_branches),
    "tag_count_match": len(src_tags) == len(tgt_tags),
}
if not src:
    # empty source (e.g. newly created repo): vacuous consistency is
    # reported as EMPTY, never as PASS
    status = "EMPTY"
elif all(conditions.values()):
    status = "PASS"
else:
    status = "FAIL"

payload = {
    "type": "verify",
    "project_id": pid,
    "backup_time_utc": ts,
    "source_url_fingerprint": hashlib.sha256(source.encode()).hexdigest()[:16],
    "target_fingerprint": hashlib.sha256(target.encode()).hexdigest()[:16],
    "default_branch": src_default,
    "default_branch_ok": default_ok,
    "source_branch_count": len(src_branches),
    "target_branch_count": len(tgt_branches),
    "source_tag_count": len(src_tags),
    "target_tag_count": len(tgt_tags),
    "source_refs_sha256": digest(src),
    "target_refs_sha256": digest(tgt),
    "missing_refs_on_target": missing,
    "unexpected_target_refs": unexpected,
    "sha_mismatches": mismatched,
    "target_other_namespaces_ignored": tgt_other_ns,
    "source_other_namespaces_excluded": sorted(
        n for n in src_other if n != "HEAD"),
    "conditions": conditions,
    "consistency_status": status,
}
with open(out, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, ensure_ascii=False, indent=2)

print(f"VERIFY {status} [{pid}] branches {len(src_branches)}/{len(tgt_branches)}"
      f" tags {len(src_tags)}/{len(tgt_tags)}"
      f" missing={len(missing)} unexpected={len(unexpected)}"
      f" mismatched={len(mismatched)} default_ok={default_ok}")
if missing:
    print("  missing:", *missing[:5], sep="\n    ")
if unexpected:
    print("  unexpected:", *unexpected[:5], sep="\n    ")
if mismatched:
    print("  mismatched:", *mismatched[:5], sep="\n    ")
sys.exit(0 if status == "PASS" else 1)
PY
