# reports/

Assessment, audit and drill reports for GIT-BACKUP-01. Run-generated
reports land in `reports/out/` (gitignored) and are uploaded as
workflow artifacts with 90-day retention.

| File | Content |
|------|---------|
| GIT-BACKUP-01-P0-ASSESSMENT.md | P0 site survey: repo identification, ref inventory, secret scan, blockers |
| GIT-BACKUP-01-ARCHITECTURE.md | System design (also mirrored in docs/) |
| GIT-BACKUP-01-SECURITY-AUDIT.md | Static security audit of this control repo |
| GIT-BACKUP-01-POC.md | POC dry-run evidence (to be produced with real credentials) |
| GIT-BACKUP-01-PAOS.md / -BECENWEB.md / -BECENPRD.md | Per-project acceptance records |
| GIT-BACKUP-01-RESTORE-DRILL.md | P5 restore drill record |
| GIT-BACKUP-01-FINAL-ACCEPTANCE.md | P6 final acceptance matrix |

Rules: reports never contain credentials, tokens, or raw secret values.
