# GIT-BACKUP-01 恢复演练记录

状态: **PENDING — 等待真实备份存在（B3/B4 + 项目启用）后执行**

占位记录，不含模拟数据。

演练框架已建成并离线实证:
- scripts/restore-test.sh（GitHub-only 凭据路径: clone/HEAD/
  branches/tags/root-commit checkout/fsck/LFS/Submodule 清点）
- tests/test-restore.sh 4/4 通过（夹具仓库全流程）

真实演练执行方式: docs/RESTORE.md；完成后登记:
恢复环境 / 起止时间 / 各项目 Clone 结果 / SHA 对账 / LFS 验证 /
Submodule 验证 / 遗留问题 / 恢复耗时 / 最终验收状态。
