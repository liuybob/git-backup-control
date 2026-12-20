# GIT-BACKUP-01 首轮正式同步记录（2026-12-19）

## 执行形态

Actions 通道首跑未落库（备份仓在两个 cron 槽后仍为空，疑似 App token/
Secrets 环节失败——待用户查看 Actions 页红叉日志确认）。经用户授权，
改由 svrnas15 本机以生产脚本直跑：**Codeup 专用只读密钥拉源 +
GitHub 账号密钥(SSH)推目标**（`GIT_BACKUP_SSH_COMMAND` 双宿主身份 +
`insteadOf` 重写；`require_api_validation` 以人工 SSH 验证等效替代：
私有性/归属/空仓均已实测）。

## 同步结果（2026-12-20 终验更新: 双项目 verify 全绿收口）

| 项目 | mirror | verify（双端 SHA 对账） | restore（仅凭 GitHub 恢复） |
|---|---|---|---|
| paos | ✅ PASS 22s（main 首推, 1 分支 0 tags） | ✅ **PASS 终验**（2026-12-20: 1/1, 0/0, default_ok=true, 零差异） | ✅ **PASS** head=`eb0bceb490f7`（=Codeup 远端 main 最新） |
| becenweb | ✅ PASS 79s（7 分支 + 1 annotated tag 首推） | ✅ **PASS 终验**（2026-12-20: 7/7, 2/2, SHA 零差异, default_ok=true——用户已在 Settings→General 将默认分支切至 master） | ✅ **PASS**（7 分支/1 tag 全在、根提交可检出、fsck 连通） |

证据: reports/out/{mirror,verify,restore}-{paos,becenweb}-2026-12-19T16*.json

## 待用户处理（2026-12-20 更新）

1. ~~becenweb 默认分支~~ ✅ 已由用户完成（Settings→General 切至
   master），2026-12-20 复验 verify 全绿。
2. **Actions 首跑失败排查（唯一遗留）**：git-backup-control → Actions
   页查看历史 run 的红色日志（最可能：BACKUP_APP_* Secrets 或 App
   安装范围）。排障通过后定时增量自动接管；在此之前增量同步由
   本机直跑通道按需执行。

## 本轮顺带修复

- restore-test 不经 gssh_init 导致多宿主覆盖失效（Host key 失败）
  → `gssh_apply_override` 抽取并接入（回归 26/26 全绿, 已推送 fe8949b）。

## 安全说明

本机直跑使用的是用户账号 SSH 密钥（非 App token），属一次性授权操作；
稳态增量仍按设计走 Actions + GitHub App 最小权限通道。

## Actions 诊断探针（2026-12-20）

本提交用于触发 validate.yml（push 触发、无 Secrets）以判定仓库 Actions 是否启用。
若 Actions 页在 1 分钟内出现 validate 运行记录 = 机制正常，问题在定时注册；
若无任何出现 = 仓库 Actions 被禁用，需 Settings → Actions → General 启用。
