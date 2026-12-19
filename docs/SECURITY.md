# SECURITY

## Threat model (short)

The backup pipeline holds two powerful primitives: a Codeup SSH key
that can READ the three source repos, and a GitHub App token that can
WRITE the three backup repos. The design goal is that leaking either
one, or compromising the control repository, does not yield more than
that read/write pair — and never a path back into Codeup.

## Controls in place

| Risk | Control |
|---|---|
| Codeup credential theft | dedicated read-only identity (never a personal dev key); key lives only in `CODEUP_SSH_PRIVATE_KEY`; written to a 0600 file inside a 0700 run dir; deleted on exit; never echoed, never in argv (GIT_SSH_COMMAND references the file path), never uploaded. |
| MITM on Codeup SSH | `StrictHostKeyChecking=yes` + `UserKnownHostsFile` pinned from `config/known_hosts.codeup`; provenance documented in that file; no keyscan-trust-on-first-use. |
| GitHub credential theft | GitHub App (not a PAT); token minted per job by SHA-pinned `actions/create-github-app-token`; scoped to the three backup repos; expires ≤1h; credential store file 0600, removed on exit. |
| Wrong-target push | schema `target_repo_pattern` = `<id>-backup`; owner from `GITHUB_BACKUP_OWNER`; API validation (private + owner + App-reachable); empty-first-run rule; heads/tags-only namespace shape check. |
| Overbroad control-repo token | `permissions: contents: read` on backup/validate; only watchdog adds read-only `actions: read`. `persist-credentials: false` on every checkout. |
| Supply chain (actions) | all third-party actions pinned to 40-char commit SHAs (checkout v7.0.1 `3d3c42e5…`, create-github-app-token v3.4.0 `f418cff3…`, upload-artifact v7.0.2 `cf430e030…`). |
| Secret leakage into reports/artifacts | reports carry fingerprints/counts/ref names only; the scanner emits pattern names, never matched values; artifacts contain report JSON/MD only, never repo content; repo mirrors live in runner temp dirs. |
| Malicious PR | `backup.yml` has no `pull_request` trigger; PRs only run `validate.yml` which has zero secrets; fork PRs get no write access to anything. |
| History secrets propagation | mirrors copy history verbatim by design; the pipeline scans each run (mode `report` default, `fail` to abort) and the becenweb rotation ledger (`docs/engineering/security-credential-rotation.md` in that repo) tracks the known 2026-09-28 redaction set. Rotation is the fix; rewriting is forbidden. |

## Known residual risks (accepted, tracked)

1. **becenweb history contains rotated-or-not-yet-rotated credentials**
   (P0 §4.2). Copying history to a private, App-scoped, zero-collaborator
   repo adds marginal exposure; the user must confirm rotation status
   before enabling (blocker B2).
2. **Backup repos are single-owner.** The GitHub account itself becomes
   a single point of compromise for backup integrity. Mitigated by
   SHA-reconciliation against Codeup each run (silent tampering with the
   backup is detected on the next run).
3. **Watchdog email delivery depends on the GitHub account's Actions
   notification settings** — must be enabled once (see OPERATIONS.md).
4. `security_scan_mode: report` does not block pushes when new
   high-confidence patterns appear; flipping to `fail` is a one-line
   policy change once the known-history set is reconciled.

## What this system deliberately does NOT do

- No business-repo webhooks, no business-repo workflow files.
- No resident daemons on svrnas15/svrnas110/vultr/Mac.
- No GitHub→Codeup writes of any kind.
- No history rewriting, ever.
- No credential storage inside this repository.
