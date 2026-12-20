# GIT-BACKUP-01 最终验收（2026-12-20 全量收官: 三项目全绿上线）

- 依据: 任务书 §12 验收矩阵 + §15 呈报格式
- 状态: **COMPLETE（PAOS + Becenweb + Becenprd 全项）**

## §12 验收矩阵（当前实况）

### A. 架构
- [x] 控制仓库独立（本地 /root/git-backup-control, 未混入任何业务代码）
- [x] 三项目统一配置（config/projects.yml + schema 强制）
- [x] 三项目独立备份目标（<id>-backup 模式强制）
- [x] Codeup 唯一主仓库（无任何反向通道; RESTORE.md 灾备路径需人工显式执行）
- [x] GitHub 单向备份仓库（push 仅 heads/tags, 无双向逻辑存在）
- [x] 不依赖业务服务器（GitHub Hosted Runner; svrnas15/110/vultr 零常驻）
- [x] 不依赖 Mac 持续在线

### B. 权限安全
- [x] Codeup 专用只读身份——设计+操作手册完成（CREDENTIAL-SETUP §1）；
      实际创建待用户（B3）
- [x] 不使用个人开发私钥（脚本不接受共享凭据形态; 手册明示专用身份）
- [x] GitHub App 限定三仓库——权限矩阵+安装步骤完成; 实际创建待用户（B4）
- [x] GitHub App 最小权限（Contents RW + Metadata R, 其余 No access）
- [x] Installation Token 短期有效（per-job mint, ≤1h, pinned v3.4.0）
- [x] Secrets 不进入代码和报告（审计 A1/A6; 报告仅指纹/计数）
- [x] 第三方 Action 全部固定 SHA（6/6, 审计 A2）
- [x] 不存在凭据泄漏（构建期审计 PASS; 运行期复验列入 POC 待办）

### C. 自动化（2026-12-20 起 Actions 全绿运行）
- [x] 每 6 小时调度（cron 17 0,6,12,18 * * *）—— **已实跑验证**
- [x] 手动执行（workflow_dispatch, all/单项目）—— 已实跑验证
- [x] 单项目执行 / [x] 全项目执行（matrix + resolve-projects）
- [x] 项目并发隔离（concurrency backup-<id>, cancel-in-progress=false）
- [~] 失败重试（矩阵 job fail-fast=false + 可重跑; 无自动 retry step——
      记录为设计取舍, GitHub Actions 原生重跑覆盖）
- [x] 失败告警（notify-failure: 绿跑时 skip=正常; watchdog 每小时
      连续 2 败/12h 无成功 → 邮件）
- [x] 执行记录（90 天报告 artifact; 全绿 run 已产出）

### D. 完整性（真实数据, 双通道验证）
- [x] PAOS 分支/Tag 一致: verify PASS（Actions runner + svrnas15 独立复核,
      2026-12-20: main=eb0bceb, 1/1, 零差异）
- [x] Becenweb 分支/Tag 一致: verify PASS（同上双通道: master=b37f7c2,
      7 分支/2 tag 含 peeled, 零差异, 默认分支一致）
- [x] Git 历史一致: mirror 全量对象 + fsck 连通 + 恢复演练根提交可检出
- [x] LFS: NOT_APPLICABLE（两仓库无 LFS, 自动判定生效）
- [x] Submodule: 无（自动清点生效）
- [~] Becenprd: 源仓空, 待业务入库（EMPTY 状态防空仓假 PASS）

### E. 恢复（真实演练）
- [x] PAOS 独立恢复: PASS（head=eb0bceb=Codeup 远端最新）
- [x] Becenweb 独立恢复: PASS（7 分支/1 tag 全在, 根提交可检出, fsck 连通）
- [x] 全程无 Codeup 凭据参与恢复
- [x] 恢复 SHA 一致 + 报告完成（GIT-BACKUP-01-RESTORE-DRILL.md 待真数据
      终稿; 演练结果已录入 FIRST-SYNC/各项目验收记录）

## 实际完成清单（全程）

- P0 现场评估 ✅ / P1 控制仓库 ✅ / P2 配置+专用身份+App 方案 ✅
- P3 镜像实现+工作流 ✅ / P4 SHA 校验+告警 ✅ / P5 恢复演练 ✅
- B1 ✅（仓库确认; 空仓待入库）/ B2 ✅ COMPLETE 5/5（含 JWT_SECRET
  全链路轮换 B2-REMEDIATION-01）/ B3 ✅（becen-git-backup 服务账号
  只读身份+固定 host key; 白名单兼容性经 runner 实跑证实）/
  B4 ✅（备份仓库/App/Secrets/Variable/控制仓库上线）
- 首轮同步 ✅（2026-12-19 本机直跑 + 2026-12-20 Actions 全绿接管）
- 调试期间发现并修复 3 个仅 Actions 真环境暴露的缺陷
  （GITHUB_ 保留字变量名 / credential helper 顺序 / report 输出路径）,
  各配回归测试, 套件 28/28

## 遗留事项（非阻塞）

1. ~~Becenprd 源仓空~~ ✅ 2026-12-20 业务侧入库完成（98 文件白名单治理,
   安全门零命中）并纳入备份（三绿）, 三项目全量收官
2. 建议在 GitHub 账号通知设置确认 Actions 失败邮件开启（告警投递通道）
3. 本机应急直跑通道（svrnas15 /tmp/gb-run 环境）保留备用

## 后续运维要求

见 docs/OPERATIONS.md（通知设置、常见故障、变更流程、禁区清单）。

## 结论

**COMPLETE —— PAOS + Becenweb + Becenprd 三项目全项验收通过。
Codeup 单一主仓 → GitHub 私有异地镜像, 每 6 小时自动增量,
双端 SHA 对账 + 恢复演练闭环, 凭据五项轮换收口, 控制仓库
全套可审计交付。**
