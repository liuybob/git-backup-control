# CREDENTIAL-SETUP (manual, user-owned steps)

Everything below runs OUTSIDE this repository with YOUR accounts.
Claude Code never needs, and must never be given, the actual secret
values. After each numbered gate, the corresponding blocker in
`reports/GIT-BACKUP-01-P0-ASSESSMENT.md` can be closed.

Prereq: P0 blockers B1 (becenprd repo URL) and B2 (becenweb credential
rotation confirmation) are decided first — see that report.

---

## 1. Codeup read-only identity  (closes B3, part 1)

1. In Codeup, create (or designate) a **service account** that is a
   non-admin member of organization `634e78d90e55ca7465983587`.
2. Grant it **read-only** access to exactly:
   `becenweb-aidev-paos`, `becenweb`. Nothing else.
   - If Codeup cannot scope per-repo read for your plan, record the real
     reachable scope and accept/reject explicitly (report it in the POC
     doc).
3. On your own machine (not a shared host):

   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/codeup-backup -C "codeup-backup-ro" -N ""
   ```

4. Add the PUBLIC key to the service account. If using a repo Deploy
   Key instead: set it read-only, and verify whether your Codeup org
   enforces an IP whitelist — GitHub-hosted runners come from Azure IP
   ranges and must be allowed. **Do not disable a whitelist to make it
   work; if it cannot be satisfied, stop and reassess (self-hosted
   fallback requires separate approval).**
5. Verify host-key trust (once): compare the fingerprint of the pinned
   key in `config/known_hosts.codeup`:

   ```bash
   ssh-keygen -lf config/known_hosts.codeup
   ```

   against Aliyun Codeup's officially published host-key fingerprint.
   If they differ: STOP, delete the file, and re-pin from the official
   source. (Provenance of the current pin is documented in the file.)
6. Smoke test (from any machine):

   ```bash
   ssh -i ~/.ssh/codeup-backup -o IdentitiesOnly=yes \
       -o UserKnownHostsFile=config/known_hosts.codeup \
       -o StrictHostKeyChecking=yes -T git@codeup.aliyun.com
   git -c core.sshCommand="ssh -i ~/.ssh/codeup-backup -o IdentitiesOnly=yes \
       -o UserKnownHostsFile=$PWD/config/known_hosts.codeup \
       -o StrictHostKeyChecking=yes" \
       ls-remote git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb.git
   # push must FAIL (read-only proof): clone a scratch repo with the key
   # and try `git push` to a disposable Codeup test repo — expect rejection.
   ```

## 2. GitHub backup repositories  (closes B4, part 1)

Using your GitHub account (`<owner>` = your login or org):

1. Create **private**, empty repositories:
   `paos-backup`, `becenweb-backup` (and `becenprd-backup` once B1 is
   resolved). No README/license/commit — they must be empty.
2. Note the exact owner name — it becomes `GITHUB_BACKUP_OWNER`.

## 3. GitHub App `becen-git-backup`  (closes B4, part 2)

1. GitHub → Settings → Developer settings → GitHub Apps → New:
   - Name: `becen-git-backup`
   - Homepage: any valid URL (e.g. the control repo URL)
   - **Expire user authorization tokens / webhook: off, no webhook URL**
   - Repository permissions:
     * **Contents: Read and write**
     * **Metadata: Read-only** (forced)
     * everything else **No access** (Actions, Administration,
       Workflows, Issues, PRs, Secrets … all No access)
   - Where can this app be installed: **Only on this account**
2. Generate a private key (.pem) — keep it locally for the next step.
3. Install the App → **Only select repositories** → exactly:
   `paos-backup`, `becenweb-backup` (+ `becenprd-backup` later).
   Never "All repositories". (It does NOT need the control repo.)
4. From the installation URL
   `https://github.com/settings/installations/<ID>` note the numeric
   **Installation ID** (only needed if you choose manual token flows;
   the pinned action auto-detects it when `repositories:` is given —
   we still record it as `BACKUP_APP_INSTALLATION_ID` for break-glass).

## 4. Control repository on GitHub  (closes B4, part 3)

1. Create a **private** repo `git-backup-control` under `<owner>`,
   push this directory (default branch `main`).
2. Repo Settings → Secrets and variables → Actions:
   - **Secrets**: `CODEUP_SSH_PRIVATE_KEY` (contents of
     `~/.ssh/codeup-backup`, the OPENSSH PRIVATE KEY block),
     `BACKUP_APP_ID`, `BACKUP_APP_PRIVATE_KEY` (the .pem),
     `BACKUP_APP_INSTALLATION_ID`.
   - **Variables**: `BACKUP_OWNER = <owner>` (the name must NOT start
     with `GITHUB_` — GitHub reserves that prefix; the workflow maps
     it to the GITHUB_BACKUP_OWNER env var for the scripts).
3. Nothing secret is committed to the repo — preflight warns if it
   finds none of these at runtime.

## 5. POC dry-run  (produces reports/GIT-BACKUP-01-POC.md)

1. Temporarily set `paos.enabled: true` in `config/projects.yml`
   (PAOS is the small repo — 3.4 MiB, no secrets).
2. Actions → backup → Run workflow → `paos`. Expect:
   - mirror job green (first run: empty-target rule satisfied),
   - verify PASS, artifact with `paos-<TS>.json/.md`.
3. Run `restore-test.sh paos` in a dispatch environment or locally
   with the secrets — PASS = drill complete.
4. Record evidence in `reports/GIT-BACKUP-01-POC.md`; flip `paos.enabled`
   back to `false` until you accept the POC.
5. Repeat the same sequence for `becenweb` **only after B2 is closed**
   (credential rotation confirmed).

## 6. Go-live

1. `paos.enabled: true` (+ `becenweb.enabled: true` after B2).
2. Confirm the next scheduled run (17 0,6,12,18 UTC) passes and the
   watchdog stays green.
3. Keep `becenprd.enabled: false` until B1 is resolved and its POC done.

## 7. Break-glass (manual token for debugging)

```bash
# JWT for the App (id, installation from secrets) -> installation token:
curl -X POST https://api.github.com/app/installations/<INSTALL_ID>/access_tokens \
  -H "Authorization: Bearer <app-jwt>"   # 1h token, Contents:RW on 3 repos
```

Use only for diagnosis; the pipeline never needs manual tokens.
