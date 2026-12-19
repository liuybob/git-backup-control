# ARCHITECTURE

## Data flow

```
                 every 6h (17 0,6,12,18 * * * UTC) or manual dispatch
                              |
                    GitHub Actions (control repo)
                              |
              validate-config + resolve-projects
                              |
        +---------------------+---------------------+
        |           per-project matrix job          |
        |  concurrency: backup-<project>            |
        |                                           |
        |  1. create-github-app-token (SHA-pinned)  |
        |  2. mirror-project.sh                     |
        |     a. config validate (schema+whitelist) |
        |     b. fresh `git clone --mirror` Codeup  |  <-- read-only SSH key
        |     c. LFS fetch --all (if used)          |      (CODEUP_SSH_PRIVATE_KEY)
        |     d. fsck --connectivity-only           |
        |     e. secret scan (report|fail)          |
        |     f. target API validation              |  <-- App installation token
        |        (private + owner + reachable)      |
        |     g. empty-first-run / shape check      |
        |     h. push --prune                       |
        |        +refs/heads/* +refs/tags/* ONLY    |  --> github.com/<owner>/<id>-backup
        |  3. verify-project.sh (SHA reconciliation)|
        |  4. report.sh -> JSON+MD artifact (90d)   |
        +---------------------+---------------------+
                              |
                    watchdog.yml (hourly)
                    2 consecutive fails / >12h no success -> alert email
```

## Component responsibilities

| Component | Responsibility |
|---|---|
| `scripts/lib/config.py` | schema validation, URL whitelists, placeholder rules, target resolution. Single enforcement point; shell scripts consume it. |
| `scripts/lib/git-auth.sh` | Codeup SSH (pinned known_hosts, `StrictHostKeyChecking=yes`, `IdentitiesOnly`) and GitHub token credential store (file 0600 in run dir, removed on exit). Secrets never in URLs, logs, or process args. |
| `scripts/mirror-project.sh` | one-shot mirror per project. Fresh clone every run (no cached copies). Push restricted to heads+tags with policy-gated `--prune` and force. |
| `scripts/verify-project.sh` | ls-remote-based reconciliation both ends: names, SHAs, peeled tags, default branch, extra refs. PASS/FAIL/BLOCKED. |
| `scripts/restore-test.sh` | GitHub-only restore drill: clone, branches/tags vs target, root-commit checkout, fsck, LFS, submodule inventory. No Codeup credentials involved. |
| `scripts/security-check.sh` | on-demand source scan (same scanner the pipeline runs between clone and push). |
| `scripts/report.sh` | merges mirror+verify JSON into the per-run report pair named `<project>-<UTC timestamp>.{json,md}`. |

## Key design decisions

1. **Real source URLs in config** (not env-name indirection). They are
   not secrets, they are statically auditable, and the schema + policy
   whitelists reject anything outside
   `git@codeup.aliyun.com:634e78d90e55ca7465983587/<name>.git`.
   Target = `https://github.com/$GITHUB_BACKUP_OWNER/<id>-backup.git`,
   owner supplied at runtime, repo name fixed by `target_repo_pattern`.
2. **refs/changes/\* excluded.** Codeup merge-request refs (204 on
   becenweb at P0) are server-side review artefacts. Backing up
   branches+tags covers the authoritative repository content; unmerged-MR
   commits are consciously out of scope (P0 §5.1).
3. **Fresh mirror clone every run** — a GitHub-hosted runner has no
   persistent cache anyway, and this guarantees "re-fetch full refs from
   Codeup" on every task (spec 7.2) with no stale-state class of bugs.
4. **Force/prune only within heads+tags refspecs.** The exact push line
   is `git push --prune <target> +refs/heads/*:refs/heads/*
   +refs/tags/*:refs/tags/*`; nothing else can be created or rewritten.
5. **First-contact protection**: an empty target is required for the
   first push (policy `first_push_requires_empty_target`), and the API
   validation proves the target is private, owned by the expected owner,
   and reachable by the App token — i.e. our designated mirror, not a
   random repo. Later runs additionally reject targets that carry refs
   outside `refs/heads|tags`.
6. **PR validation is credential-free** (`validate.yml` has no secrets;
   `backup.yml` never runs on pull_request).
7. **Watchdog needs `actions: read`** to read its own run history — a
   documented, read-only deviation so the spec §10 alerting requirements
   (2 consecutive failures / >12h without success) are implementable
   without any new credential.
8. **jsonschema with graceful fallback**: config validation uses
   `jsonschema` when present (CI pins 4.26.0) and otherwise a built-in
   minimal validator covering exactly our schema subset, so the scripts
   run anywhere with python3+PyYAML only.

## Failure taxonomy

- mirror exit 1: clone/scan/validation/push failure (job fails, email)
- mirror exit 2: project disabled (skip)
- verify exit 0/1/2: PASS / FAIL / BLOCKED(auth/connectivity)
- restore exit 0/1: drill pass/fail; exit 2 disabled

## Concurrency

Matrix job `concurrency: backup-<project>` with `cancel-in-progress:
false` — one mirror task per project, never two, never cancelled
mid-push.
