# git-backup-control

Unified Codeup → GitHub backup infrastructure for three projects:
**PAOS**, **Becenweb**, **Becenprd** (becenprd pending repository
identification, kept disabled).

## Principles

- **Codeup is the only primary repository.** GitHub is a one-way,
  private, off-site backup. No GitHub→Codeup sync, ever.
- **Isolation**: this control repository is independent of the three
  business repositories. No backup logic lives in business repos, no
  resident service runs on any business server, and the Mac does not
  need to stay online. Execution happens on GitHub-hosted runners.
- **Least privilege**: a dedicated read-only Codeup SSH identity reads
  the sources; a minimally-permissioned GitHub App (`becen-git-backup`,
  Contents: RW + Metadata: R only, installed on exactly three backup
  repos) writes the targets; the control repo's own GITHUB_TOKEN stays
  `contents: read`.
- **Verified completeness**: every run reconciles branch/tag names,
  SHAs, and peeled annotated-tag SHAs between both ends; restore drills
  prove the backups stand alone without Codeup credentials.

## Layout

```
.github/workflows/   backup.yml (secret-bearing) / validate.yml (PR, no secrets)
                    / watchdog.yml (run-history alerting)
config/             projects.yml, policy.yml, known_hosts.codeup (pinned)
scripts/            preflight, mirror, verify, restore-test, security-check, report
scripts/lib/        config engine (schema+whitelist), git auth helpers, secret scanner
schemas/            JSON schemas for config files
tests/              offline fixture-based test suite (tests/run-all.sh)
docs/               ARCHITECTURE / SECURITY / OPERATIONS / RESTORE / CREDENTIAL-SETUP
reports/            assessment + audit records; run outputs go to reports/out/
```

## Quick start (local, no secrets)

```bash
scripts/preflight.sh      # static checks + config validation
tests/run-all.sh          # offline fixture tests (mirror/verify/restore/report)
```

## Enabling real backups

Everything that touches the outside world is a manual, user-owned step:
follow `docs/CREDENTIAL-SETUP.md` (Codeup read-only identity, GitHub
repos + App + Secrets), run the POC, then flip `enabled: true` per
project in `config/projects.yml`. See `reports/GIT-BACKUP-01-P0-ASSESSMENT.md`
for the current blocker list (B1–B4).

## Scope decisions (deliberate)

- Backup scope = `refs/heads/*` + `refs/tags/*` only. Codeup
  `refs/changes/*` (merge-request refs) are excluded.
- Local-only branches/tags on svrnas15 working copies are **not** backup
  sources; the Codeup remote is the single source of truth.
- History is mirrored verbatim — secrets found in history are handled by
  rotation (see the rotation ledger referenced in the P0 assessment),
  never by history rewriting.
