# GIT-BACKUP-01 架构报告（摘要）

完整设计文档: `docs/ARCHITECTURE.md`（本文件为交付清单要求的
reports/ 概要 + P0 实测事实锚定）。

## 形态

- 控制仓库 `git-backup-control`（本仓库）独立于三个业务仓库。
- GitHub Hosted Runner 执行；业务服务器/`Mac` 零常驻。
- 单向: Codeup(主) → GitHub(私备份)，SHA 对账 + 恢复演练闭环。

## P0 实测锚点（2026-12-18）

| 项 | PAOS | Becenweb | Becenprd |
|---|---|---|---|
| Codeup 仓库 | becenweb-aidev-paos.git | becenweb.git | 未识别(B1) |
| 默认分支 | main | master | - |
| 远端分支 | 1 | 7 | - |
| 远端 Tags | 0 | 1 (annotated) | - |
| 特殊 refs | 无 | refs/changes/* ×204(排除) | - |
| 规模 | 3.35 MiB / 53 commits | 59.19 MiB pack / 878 commits | - |
| LFS/Submodule | 无/无 | 无/无 | - |
| 历史敏感信息 | 仅测试夹具 | 已登记轮换台账(待确认 B2) | - |

## 管线

validate-config → resolve-projects → [per-project: app-token →
mirror(clone→LFS→fsck→scan→API 校验→push --prune heads/tags only) →
verify(双端 SHA 对账) → report(90d artifact)] → notify-failure;
watchdog 每小时核对运行历史（连续 2 败 / 12h 无成功 → 告警邮件）。

## 关键设计决策（详见 docs/ARCHITECTURE.md）

1. 源地址明文入库（非秘密，可静态审计），三层白名单强制。
2. refs/changes/* 不入备份（未合并 MR 提交，登记接受）。
3. 每次全量重新 mirror clone（无缓存态）。
4. force/prune 仅限 heads+tags refspec。
5. 首推空仓库 + API 三重校验（私有/归属/安装可达）。
6. PR 验证零凭据（validate.yml）。
7. watchdog actions:read 只读偏离（满足 §10 告警需求）。
