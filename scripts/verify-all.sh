#!/usr/bin/env bash
# verify-all.sh [project-id ...]
# No args = all enabled projects. Aggregates verify-project.sh results.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LIB_DIR="$SCRIPT_DIR/lib"
CONFIG_DIR=${CONFIG_DIR:-$(dirname "$SCRIPT_DIR")/config}

if [ $# -gt 0 ]; then
    PROJECTS="$*"
else
    PROJECTS=$("$LIB_DIR/config.py" list-enabled "$CONFIG_DIR")
fi

if [ -z "$PROJECTS" ]; then
    echo "verify-all: no enabled projects" >&2
    exit 0
fi

WORST=0
FAILED_LIST=""
SKIPPED_LIST=""
for p in $PROJECTS; do
    if "$SCRIPT_DIR/verify-project.sh" "$p"; then
        :
    else
        RC=$?
        if [ "$RC" -eq 2 ]; then SKIPPED_LIST="$SKIPPED_LIST $p";
        else FAILED_LIST="$FAILED_LIST $p"; WORST=1; fi
    fi
done

echo
echo "== verify-all summary =="
for p in $PROJECTS; do
    mark=PASS
    case " $FAILED_LIST " in *" $p "*) mark=FAIL;; esac
    case " $SKIPPED_LIST " in *" $p "*) mark=SKIP/BLOCKED;; esac
    printf '  %-12s %s\n' "$p" "$mark"
done
exit "$WORST"
