# OPERATIONS

## Routine (automated)

| Cadence | What runs |
|---|---|
| every 6h (17 0,6,12,18 UTC) | `backup.yml` mirrors all enabled projects |
| hourly (:47) | `watchdog.yml` checks backup run history |
| every PR / push | `validate.yml` static checks + offline tests |

## One-time account settings

- GitHub → Settings → Notifications → **Actions: enable email
  notifications** (at least "Failure" for the control repo). This is the
  failure-alert delivery channel.

## Manual runs

Actions → backup → Run workflow → choose `all` / single project.
Manual runs pass through the same validation chain — nothing is bypassed.

## Reading a run

1. Job `backup (paos)` green = mirror + verify passed.
2. Artifact `report-<project>-<run_id>` contains
   `<project>-<TS>.json/.md` — the reconciliation table
   (branches/tags counts, refs sha256 both sides, mismatch lists).
3. `verify: FAIL` with mismatches = target drifted from source —
   investigate before the next run overwrites; the report keeps the
   pre-push fingerprints.

## Common failures

| Symptom | Cause | Fix |
|---|---|---|
| `ls-remote on source failed` / permission denied (publickey) | Codeup key revoked/expired, or whitelist | rotate the service-account key, update `CODEUP_SSH_PRIVATE_KEY` |
| `target repo API returned 404` | App not installed on that repo / repo missing | install App on the three backup repos |
| `target repo validation failed: NOT private` | repo created public | make it private before first run |
| `target is non-empty` on first contact | repo not empty | use a fresh empty repo (first-push rule) |
| verify FAIL after manual fiddling in backup repo | GitHub-side writes are forbidden | delete+recreate the backup repo, rerun |
| watchdog "2 consecutive failed runs" | see the failing run's log | act on the first failure's cause |

## Changing what gets backed up

- Enable a project: `config/projects.yml` → `enabled: true` (only after
  POC for that project).
- Disable a project: `enabled: false` (policy `allow_project_disable`).
- Becenprd: still `PLACEHOLDER-UNVERIFIED` until P0 blocker B1 is
  resolved by the user; schema refuses placeholder+enabled.

## Housekeeping

- Artifacts auto-expire after 90 days (`report_retention_days: 90`).
- Local runs write to `reports/out/` (gitignored) — safe to purge.
- Re-run the offline suite after any script/config change:
  `tests/run-all.sh`.

## Forbidden actions (policy-enforced or review-enforced)

- pushing to any repo not named `<id>-backup` under `GITHUB_BACKUP_OWNER`
- force/deletion outside `refs/heads/*` + `refs/tags/*`
- disabling `require_api_validation` or the empty-first-run rule
- putting credentials in this repository
- syncing anything GitHub → Codeup
