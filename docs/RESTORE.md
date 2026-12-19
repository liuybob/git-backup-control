# RESTORE

## Principle

A backup is real only if it restores without Codeup. All restore paths
use GitHub-only credentials.

## Automated drill (P5)

```
GITHUB_BACKUP_OWNER=<owner> GH_TOKEN=<installation token> \
CODEUP_SSH_PRIVATE_KEY=<read-only key> \
scripts/restore-test.sh all
```

Checks per project: plain clone, HEAD readable, remote-tracking branches
== target branches, tags == target tags, root-commit checkout,
`git fsck --connectivity-only`, LFS pull (if used), submodule inventory.
Output: `reports/restore-<project>-<TS>.json` and the drill record
template for `reports/GIT-BACKUP-01-RESTORE-DRILL.md`.

The drill runs in an isolated temp dir and never touches existing local
project checkouts.

## Real disaster restore (Codeup unavailable)

```bash
git clone --mirror https://github.com/<owner>/becenweb-backup.git
cd becenweb-backup.git
git remote remove origin            # backup origin is GitHub
# recreate on any new git server, e.g. a fresh Codeup repo:
git remote add neworigin git@codeup.aliyun.com:<org>/<repo>.git
git push --mirror neworigin         # acceptable HERE: disaster recovery,
                                    # explicit, human-driven — this is the
                                    # only sanctioned GitHub->Codeup write
```

Notes:

- The mirror contains exactly `refs/heads/*` and `refs/tags/*` (plus
  GitHub's own `refs/pull/*`, which `--mirror` will also try to push —
  push heads/tags selectively instead if that matters to the target):
  ```
  git push neworigin '+refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*'
  ```
- Working copies restore with full history:
  `git clone https://github.com/<owner>/<repo>-backup.git`
- LFS objects (if ever used) are included via `git lfs fetch --all` /
  `git lfs pull` inside the backup repo.

## What is NOT in the backup

- Codeup `refs/changes/*` (unmerged merge-request commits)
- svrnas15-local-only branches/tags (never pushed to Codeup)
- Codeup repo settings, members, webhooks, protected-branch rules —
  these must be reconfigured on the new host
