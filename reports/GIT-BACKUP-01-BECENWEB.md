# GIT-BACKUP-01 BECENWEB 验收记录

状态: **PASS —— 正式备份已上线（2026-12-19 首推, 2026-12-20 终验全绿）；
B2 五项凭据 5/5 COMPLETE（含 JWT_SECRET 全链路轮换）**

## 正式备份记录（GitHub: liuybob/becenweb）

| 项 | 值 |
|---|---|
| 首次成功备份 | 2026-12-19T16:28:30Z（本机直跑, 79s, 7 分支 + 1 annotated tag 首推） |
| 最后成功 SHA | master = `b37f7c27872fc70660d13002fd854e0d1d92c5dd` |
| verify 终验 | **PASS**（2026-12-20: 分支 7/7, tag 2/2 含 peeled, SHA 零差异, default_ok=true——默认分支已由用户在 Settings→General 切至 master） |
| 恢复演练 | **PASS**（7 分支/1 tag 全在; 根提交可检出; fsck 连通; refs/changes×204 按范围决策排除） |
| 报告对 | reports/out/becenweb-2026-12-20T103236Z.{json,md} |

## B2 凭据收口记录（2026-12-18/19, 详见 B2-REMEDIATION-01-FINAL.md）

## B2 轮换状态实测（2026-12-18，方法与证据）

依据仓库内台账 docs/engineering/security-credential-rotation.md，
从 git 历史提取旧值（仅入 0600 临时文件，验证后即焚）逐项实测：

| # | 凭据 | 验证方法 | 结果 |
|---|------|---------|------|
| 1.1 | PG `supabase_admin` 密码（DBUser.Supa） | 旧密码对 127.0.0.1:5432/5436 认证试探 + 当前 backend/.env 对比 | ✅ **已轮换**（两端均拒绝旧值；现密码 48 位） |
| 1.2 | 云端测试库密码（j7AnlHQlLdlVI72I@db.tbgcsotylmlhqpizxjvs） | 当前配置引用检查 + 项目 DNS/HTTPS 探测 | ✅ **风险消除**：云项目已删除（DNS 不再解析）；旧密码在当前任何文件零残留 |
| 1.3 | GitHub PAT `ghp_6Xkc…UqZo` | 台账规定法: `GET api.github.com/user` 带 token | ⛔ **未轮换 — 令牌仍然有效（HTTP 200）** |
| 1.4 | 后端 JWT 签名密钥 `Bw9uYW…` | 历史值 vs 当前 backend/.env JWT_SECRET | ⛔ **未轮换 — 与当前生产值完全一致** |
| 1.5 | Supabase anon/service keys（tbgcsotylmlhqpizxjvs） | 同 1.2 项目 + 历史标注提取 | ✅ **风险消除**：项目已删除，密钥随之失效 |

## 待用户处置（B2 收口条件）

1. **立即 revoke ghp_6Xkc…**：GitHub → Settings → Developer settings →
   Personal access tokens → 删除该 token（台账备注: 历史遗留，revoke 即可
   无需重发）。验证: 同一 curl 应返回 401。
2. **轮换 JWT_SECRET**：生成新值写入未追踪的 backend/.env（当前值为
   泄露值），业务低峰重启后端使旧 token 全失效（用户需重新登录）。
   —— 台账 1.4 原文路径照做即可。

两项完成后 B2 关闭，becenweb 可进入 POC。

## 其余依赖: B3、B4

P0 基线见 reports/GIT-BACKUP-01-P0-ASSESSMENT.md §3。
首次真实备份后在本文件登记: 备份时间 / 分支+Tag SHA 全量对账 /
verify PASS / 最后成功 SHA / 恢复演练结果。
