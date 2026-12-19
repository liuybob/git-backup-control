#!/usr/bin/env bash
# security-check.sh <project-id>
#
# On-demand secret-pattern scan of a project's SOURCE repository.
# Clones a throwaway mirror and runs lib/secret_scan.py. Read-only.
# Used for ad-hoc audits; the scheduled pipeline runs the same scanner
# inside mirror-project.sh (between clone and push).
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(dirname "$SCRIPT_DIR")
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$REPO_ROOT/config}
REPORT_DIR=${REPORT_DIR:-$REPO_ROOT/reports/out}
mkdir -p "$REPORT_DIR"

PROJECT_ID=${1:?usage: security-check.sh <project-id>}
TS=$(date -u +%Y-%m-%dT%H%M%SZ)

source "$LIB_DIR/git-auth.sh"

"$LIB_DIR/config.py" validate "$CONFIG_DIR" >/dev/null 2>&1 \
    || { echo "SECURITY-CHECK: config invalid" >&2; exit 2; }

SOURCE=$("$LIB_DIR/config.py" show "$PROJECT_ID" source "$CONFIG_DIR")
[ "$SOURCE" != "PLACEHOLDER-UNVERIFIED" ] \
    || { echo "SECURITY-CHECK [$PROJECT_ID]: source is a placeholder" >&2; exit 2; }

WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/gb-secscan-XXXXXX")
chmod 700 "$WORKDIR"
trap 'rm -rf "$WORKDIR"' EXIT
gssh_init "$WORKDIR" "$SOURCE"

git clone --mirror --quiet "$SOURCE" "$WORKDIR/mirror.git"

OUT="$REPORT_DIR/secscan-$PROJECT_ID-$TS.json"
python3 "$LIB_DIR/secret_scan.py" --repo "$WORKDIR/mirror.git" \
    --json-out "$OUT"

HIGH=$(python3 -c "import json;print(json.load(open('$OUT'))['high_confidence_count'])")
echo "SECURITY-CHECK [$PROJECT_ID]: high-confidence=$HIGH report=$OUT"
[ "$HIGH" -eq 0 ] && exit 0 || exit 1
