# GIT-BACKUP-01 最终验收（当前状态: 构建完成, 外部门槛未解除）

- 日期: 2026-12-18 (UTC)
- 依据: 任务书 §12 验收矩阵 + §15 呈报格式
- 状态: **PARTIAL**（工程构建 100% 完成；所有需要外部账号/授权的
  实操项按任务书边界移交用户，未发生任何对外真实同步）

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

### C. 自动化
- [x] 每 6 小时调度（cron 17 0,6,12,18 * * *）
- [x] 手动执行（workflow_dispatch, all/单项目）
- [x] 单项目执行 / [x] 全项目执行（matrix + resolve-projects）
- [x] 项目并发隔离（concurrency backup-<id>, cancel-in-progress=false）
- [~] 失败重试（矩阵 job fail-fast=false + 可重跑; 无自动 retry step——
      记录为设计取舍, GitHub Actions 原生重跑覆盖）
- [x] 失败告警（notify-failure + watchdog 连续 2 败/12h 无成功 → 邮件）
- [x] 执行记录（90 天报告 artifact）

### D. 完整性 —— 管线已建成并经夹具测试证实;
      真实仓库数据待启用后产生
- [x] 校验逻辑: 分支/Tag 数量与名称、逐 SHA、annotated peeled SHA、
      默认分支、意外目标端引用（test-verify 4/4 实证, 含篡改检出）
- [~] PAOS/Becenweb/Becenprd 生产一致性: BLOCKED（项目 enabled=false,
      待 B2/B3/B4 解除后首轮真实备份产生数据）
- [x] LFS: NOT_APPLICABLE 已实现自动判定（两仓库 P0 实测无 LFS）
- [x] Submodule: 自动清点+缺口报告（两仓库 P0 实测无 submodule）

### E. 恢复
- [x] 恢复演练框架 + 夹具实证（test-restore 4/4: clone/branches/tags/
      root-commit checkout/fsck）
- [~] 三项目真实独立恢复: NOT VERIFIED（依赖真实备份存在）

## 实际完成 / 未完成清单

已完成（本地, 授权范围内）:
P0 现场评估 ✅ / P1 控制仓库 ✅ / P2 配置+凭据方案 ✅ /
P3 镜像实现+工作流 ✅ / P4 SHA 校验+告警 ✅ /
P5 恢复演练框架 ✅（真实演练待凭据）/ 安全审计 ✅

未完成（外部授权缺口, 移交用户）:
- ~~B1~~ ✅ 已解除（2026-12-18）: 仓库 `…/Becenprd.git` 用户确认并实测存在,
  但为**空仓库**（0 分支/0 提交, 默认分支预设 master）——待业务侧入库
  后方可备份; verify 已加 EMPTY 状态防空仓假 PASS
- B2: **实测完成（2026-12-18）: 3/5 消除, 2 项高危未轮换**
  ✅ 1.1 supabase_admin 密码已轮换; ✅ 1.2 云测试库+1.5 supabase keys
  随云项目删除而失效; ⛔ 1.3 GitHub PAT ghp_6Xkc… **仍有效(HTTP 200)
  需立即 revoke**; ⛔ 1.4 JWT_SECRET **仍为泄露原值** 需低峰轮换
- B3: Codeup 专用只读身份 + IP 白名单兼容性实测（CREDENTIAL-SETUP §1）
- B4: GitHub 三备份仓库 + App + Secrets + 控制仓库上线（§2–§5）
- POC 真实试跑 + 三项目正式启用 + 真实恢复演练报告

## 后续运维要求

见 docs/OPERATIONS.md（通知设置、常见故障、变更流程、禁区清单）。

## 结论

**PARTIAL** —— 工程与验证体系建成并通过全部离线测试；
正式数据通道等待用户完成 B1–B4 外部配置。
严禁在解除前将任何项目 enabled 置 true（schema 双保险已生效）。
