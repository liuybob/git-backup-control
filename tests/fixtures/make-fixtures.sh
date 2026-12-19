#!/usr/bin/env bash
# make-fixtures.sh - build deterministic local fixture repositories for
# the unit tests. No network, no secrets.
#
# Layout under tests/fixtures/work/:
#   src-a.git      source repo: main(3 commits) + release/one(+1)
#                  annotated tag v1.0 + lightweight tag lw
#                  + refs/changes/1/1 (codeup-style MR ref, orphan commit)
#   tgt-a.git      empty bare target
#   cfg/           generated projects.yml + policy.yml for tests
set -euo pipefail

FIXTURE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK="$FIXTURE_DIR/work"
rm -rf "$WORK"
mkdir -p "$WORK"
WORK=$(cd "$WORK" && pwd)

export GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@test.local
export GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@test.local
export GIT_AUTHOR_DATE="2026-12-01T00:00:00+00:00"
export GIT_COMMITTER_DATE="2026-12-01T00:00:00+00:00"

git init --bare -q --initial-branch=main "$WORK/src-a.git"
# target intentionally created with a DIFFERENT default HEAD (master):
# regression fixture for the dangling-target-HEAD defect caught in the
# real PAOS POC (2026-12-18) -- mirror must realign it to source default.
git init --bare -q "$WORK/tgt-a.git"

SEED=$(mktemp -d)
trap 'rm -rf "$SEED"' EXIT
cd "$SEED"
git init -q --initial-branch=main .
echo "readme v1" > README.md
git add README.md
git commit -q -m "c1: initial"
echo "readme v2" > README.md
git commit -qam "c2: second"
echo "readme v3" > README.md
git commit -qam "c3: third"

git checkout -q -b release/one
echo "release note" > RELEASE.md
git add RELEASE.md
git commit -q -m "r1: release one"

git checkout -q main
git tag -a v1.0 -m "anchor tag" HEAD~1
git tag lw release/one

git remote add origin "$WORK/src-a.git"
git push -q origin main release/one
git push -q origin v1.0 lw

# codeup-style merge-request ref pointing at an orphan commit
git checkout -q --orphan changes-1
echo "mr-only change" > MR.md
git add MR.md
git commit -q -m "mr1: only reachable via refs/changes"
git push -q origin HEAD:refs/changes/1/1

# generated test config (absolute paths)
mkdir -p "$WORK/cfg"
cat > "$WORK/cfg/projects.yml" <<YAML
version: 1
projects:
  - id: paos
    name: PAOS-fixture
    source: file://$WORK/src-a.git
    target_repo: file://$WORK/tgt-a.git
    enabled: true
YAML
cat > "$WORK/cfg/policy.yml" <<'YAML'
version: 1
allowed_source_host: codeup.aliyun.com
allowed_source_org: "634e78d90e55ca7465983587"
allow_file_sources: true
allowed_target_host: github.com
target_owner_env: GITHUB_BACKUP_OWNER
target_repo_pattern: "{id}-backup"
allow_file_targets: true
allow_branch_deletion: true
allow_tag_deletion: true
allow_force_update: true
sync_lfs: true
require_lfs_integrity: true
first_push_requires_empty_target: true
require_api_validation: false
max_runtime_minutes: 30
retry_attempts: 2
report_retention_days: 90
allow_project_disable: true
security_scan_mode: report
YAML

echo "fixtures ready at $WORK"
