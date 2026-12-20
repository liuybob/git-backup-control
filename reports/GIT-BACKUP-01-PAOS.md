# GIT-BACKUP-01 PAOS 验收记录

状态: **PASS —— 正式备份已上线（2026-12-19 首推, 2026-12-20 终验全绿）**

## 正式备份记录（GitHub: liuybob/becenweb-aidev-paos）

| 项 | 值 |
|---|---|
| 首次成功备份 | 2026-12-19T16:28:02Z（本机直跑: Codeup 只读密钥 + 账号 SSH 推送, 22s） |
| 最后成功 SHA | main = `eb0bceb490f722d061a17c210c6f8bc07958fedf` |
| verify 终验 | **PASS**（2026-12-20: 1/1 分支, 0 tags, 零差异, default_ok=true） |
| 恢复演练 | **PASS**（head=eb0bceb = Codeup 远端最新; 根提交可检出; fsck 连通） |
| 报告对 | reports/out/paos-2026-12-20T103241Z.{json,md} |

## POC Phase 1 证据（2026-12-18, 真实源×本地目标）

- mirror 首跑+增量: PASS（各 7s）
- verify: PASS（branches 1/1, tags 0/0, default_ok=true, 零差异）
- restore: PASS（恢复 HEAD `eb0bceb490f7` = Codeup 远端 main 最新,
  无 Codeup 凭据参与恢复）
- 安全扫描: 609 blobs, 1 高置信命中 = 治理扫描器测试夹具(P0 已定性)
- 证据文件: reports/out/paos-2026-12-18T161249Z.{json,md} 及
  mirror-/verify-/restore-/secscan- 系列
- 期间发现并修复目标 HEAD 悬空缺陷(详见 GIT-BACKUP-01-POC.md)

## P0 基线

remote main = eb0bceb…（恢复实测一致）, 1 分支 0 tags, 3.35 MiB,
无 LFS/Submodule, 无 refs/changes。

## Phase 2 待办（B3/B4 后）

GitHub 目标 paos-backup 首推（API 校验+empty 首推规则）→ 本文件登记
正式最后成功 SHA / 备份时间 / 恢复演练。
