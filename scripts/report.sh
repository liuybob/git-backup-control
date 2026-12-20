#!/usr/bin/env bash
# report.sh <project-id> <mirror-json> <verify-json>
#
# Merge mirror + verify results into the per-run report pair:
#   reports/out/<project-id>-<TS>.json   (machine readable)
#   reports/out/<project-id>-<TS>.md     (human readable)
# Sensitive values never enter reports: only fingerprints, counts,
# statuses and ref names.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
# default lands INSIDE the repository (same convention as mirror/verify);
# the historical ../reports/out default escaped one level above the repo
# and only failed when REPORT_DIR was not exported (caught on Actions)
REPORT_DIR=${REPORT_DIR:-$REPO_ROOT/reports/out}

PROJECT_ID=${1:?usage: report.sh <project-id> <mirror-json> <verify-json>}
MIRROR_JSON=${2:?mirror json path}
VERIFY_JSON=${3:?verify json path}

python3 - "$PROJECT_ID" "$MIRROR_JSON" "$VERIFY_JSON" "$REPORT_DIR" <<'PY'
import json, os, sys

pid, mirror_path, verify_path, report_dir = sys.argv[1:5]
mirror = json.load(open(mirror_path, encoding="utf-8"))
verify = json.load(open(verify_path, encoding="utf-8"))
ts = verify.get("backup_time_utc") or mirror["backup_time_utc"]

combined = {
    "project_id": pid,
    "backup_time_utc": ts,
    "source_url_fingerprint": verify.get("source_url_fingerprint"),
    "target_fingerprint": verify.get("target_fingerprint"),
    "mirror": mirror,
    "verify": verify,
    "overall_status": (
        "PASS" if mirror.get("status") == "PASS"
        and verify.get("consistency_status") == "PASS" else "FAIL"
    ),
}

base = os.path.join(report_dir, f"{pid}-{ts}")
with open(base + ".json", "w", encoding="utf-8") as fh:
    json.dump(combined, fh, ensure_ascii=False, indent=2)

v = verify
md = f"""# Backup report: {pid} @ {ts}

- overall: **{combined['overall_status']}**
- mirror: {mirror.get('status')} ({mirror.get('duration_seconds')}s, first_run={mirror.get('first_run')})
- verify: {v.get('consistency_status')}
- default branch: {v.get('default_branch')} (ok={v.get('default_branch_ok')})

## Ref reconciliation

| metric | source | target |
|---|---|---|
| branches | {v.get('source_branch_count')} | {v.get('target_branch_count')} |
| tags | {v.get('source_tag_count')} | {v.get('target_tag_count')} |
| refs sha256 | `{v.get('source_refs_sha256')}` | `{v.get('target_refs_sha256')}` |

- missing refs on target: {len(v.get('missing_refs_on_target', []))}
- unexpected target refs: {len(v.get('unexpected_target_refs', []))}
- SHA mismatches: {len(v.get('sha_mismatches', []))}

## Content flags

- LFS: {mirror.get('lfs')}  (NOT_APPLICABLE = repo does not use LFS)
- submodules: {mirror.get('submodules')}
- security scan ({mirror.get('security_scan_mode')}):
  {mirror['security_scan']['high_confidence_count']} high-confidence,
  {mirror['security_scan']['low_confidence_count']} low-confidence
  pattern hits (paths in scan artifact)

## Scope notes

- backup scope is refs/heads/* + refs/tags/* only; Codeup refs/changes/*
  (merge-request refs) are deliberately excluded
- source URL fingerprint: `{combined['source_url_fingerprint']}`
"""
with open(base + ".md", "w", encoding="utf-8") as fh:
    fh.write(md)

summary = os.environ.get("GITHUB_STEP_SUMMARY")
if summary:
    with open(summary, "a", encoding="utf-8") as fh:
        fh.write(
            f"| {pid} | {combined['overall_status']} | "
            f"{v.get('source_branch_count')}→{v.get('target_branch_count')} br | "
            f"{v.get('source_tag_count')}→{v.get('target_tag_count')} tags | "
            f"{ts} |\n")
print(base + ".json")
print(base + ".md")
PY
