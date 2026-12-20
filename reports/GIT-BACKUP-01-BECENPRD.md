# GIT-BACKUP-01 BECENPRD 验收记录

状态: **PASS —— 正式备份已上线（2026-12-20 入库+首推+终验全绿）**

## 业务侧入库（B1 终结, 2026-12-20）

- `/becenprd` 生产栈配置首次纳入版本控制并推送 Codeup `Becenprd.git`
  （master=`10dddf49`, 98 文件 / 6954 行）
- **白名单式 .gitignore**：默认忽略一切, 仅纳入 bin/ conf/模板 runbooks/
  s3gate2 compose supabase compose+bootstrap SQL
- **安全门零命中**（暂存内容全模式扫描: PEM/AKIA/LTAI/ghp/cipher-pass/
  webhook/口令赋值）—— 有意排除: secrets/, 渲染真值 pg-prd.yml,
  pgbackrest cipher-pass conf, p0-alert.env, supabase/.env, cert/,
  evidence/(日志含密码输出), 运行时数据
- 推送身份: hi30925842 日常账号（svrnas15 ed25519 公钥注册, 替代被
  12-19 密钥更换覆盖的旧 RSA 键）

## 正式备份记录（GitHub: liuybob/Becenprd）

| 项 | 值 |
|---|---|
| 首次成功备份 | 2026-12-20T16:19:50Z（本机直跑 14s, first_run 首推空仓规则满足） |
| 最后成功 SHA | master = `10dddf49bdc8f094b95f2cb8d227c5738cb7e561` |
| verify | **PASS**（1/1 分支, 0 tags, 零差异, default_ok=true） |
| 恢复演练 | **PASS**（head=10dddf49, 根提交可检出, fsck 连通） |
| 安全扫描 | 0 命中（入库前白名单治理的直接结果） |
| 报告对 | reports/out/becenprd-2026-12-20T16*.json/.md |

## 前置记录（P0, 2026-12-18）

仓库确认存在但为空（用户供 URL, 大写 B——Codeup 路径区分大小写）；
默认分支预设 master; 空仓期 verify 以 EMPTY 状态防空转假 PASS。
