# GIT-BACKUP-01 POC 试跑记录

## Phase 1（2026-12-18 完成）: 真实源 × 本地目标 —— **PASS**

**形态**: Codeup 真实仓库（生产脚本原样、真实 SSH 拉取）→ 本地 bare
目标仓（B3/B4 未解除，GitHub 目标不可用时的诚实降级形态；不冒充
GitHub 正式备份）。POC 配置: /tmp/gb-poc/cfg（生产 config 零改动）。
调查用 Codeup 身份为 svrnas15 日常账号（hi30925842，只读拉取）；
正式备份仍须换 B3 专用只读身份。

### PAOS（becenweb-aidev-paos）全链路实测

| 阶段 | 结果 | 证据 |
|---|---|---|
| mirror 首跑 | PASS 7s（真 clone，1 分支 0 tags，首推空目标） | reports/out/mirror-paos-2026-12-18T161027Z.json |
| 增量跑 | PASS 7s（Everything up-to-date；HEAD 对齐） | reports/out/mirror-paos-2026-12-18T161242Z.json |
| verify（Codeup 端 vs 备份端 ls-remote 对账） | **PASS**（branches 1/1, tags 0/0, missing/unexpected/mismatched=0, default_ok=true） | reports/out/verify-paos-*.json |
| restore（仅凭备份仓，无 Codeup 凭据） | **PASS**（恢复 HEAD=`eb0bceb490f7` = 远端 main 最新；根提交可 checkout；fsck 连通） | reports/out/restore-paos-*.json |
| 安全扫描 | 609 blobs，1 高置信命中 = P0 已定性测试夹具（patch-pipeline.test.ts 假 PEM） | reports/out/secscan-paos-*.json |
| 报告对 | paos-2026-12-18T161249Z.{json,md} | reports/out/ |

**备份新鲜度实证**: 恢复 HEAD `eb0bceb` 比 svrnas15 本地工作副本
（d8e079b）新 —— 备份取自 Codeup 远端权威，不受本地滞后影响。

### 实战价值: 抓到并修复一个真实缺陷

首跑 restore 失败暴露: 本地目标仓 `git init --bare` 默认 HEAD(master)
与源默认分支(main)不一致 → 目标 HEAD 悬空 → clone 无法 checkout。
单元测试因夹具恰好同名未覆盖。处置:
- mirror-project.sh 增加"目标默认分支对齐"步骤（file:// 目标直接
  symbolic-ref 修正；https 目标记录并交由 verify 核验——GitHub 空
  仓首推会自动设定默认分支，App 无 Administration 权限故不 PATCH）
- verify-project.sh 强化: 目标端 HEAD symref 必须等于源默认分支
- 夹具改为目标仓故意异名 HEAD，缺陷场景永久回归覆盖
- 全套测试 26/26 复归通过

### Phase 2（待 B3/B4）: GitHub 真实目标 —— PENDING

前置: CREDENTIAL-SETUP.md §1–§4 完成后，按 §5 以 paos 开跑
（预期与 Phase 1 同路径，仅目标换 https://github.com/<owner>/paos-backup.git
并叠加 API 三重校验: private/owner/App 安装可达）。
