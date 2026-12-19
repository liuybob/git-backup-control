# GIT-BACKUP-01 安全审计（控制仓库静态审计）

- 日期: 2026-12-18 (UTC)
- 范围: git-backup-control 本地构建产物（scripts/ workflows/ config/ docs/ tests/）
- 方法: 模式扫描 + 逐项核查（证据可复现，命令见各节）

## 结论: PASS（构建期静态审计）

运行期（真实凭据介入后）需在 POC 阶段复验 —— 见文末待办。

## 核查项与证据

### A1. 凭据泄漏扫描 — PASS

对全部 .sh/.py/.yml/.md/.json 扫描 PEM/AKIA/LTAI/ghp_/sk- 模式，
唯一命中为 secret_scan.py 自身的检测样例（AWS 官方文档示例密钥
`AKIAIOSFODNN7EXAMPLE`，用作白名单），无任何真实凭据。

### A2. 第三方 Action 固定 — PASS

6 处 `uses:` 全部固定到完整 40 位 commit SHA:
- actions/checkout          @3d3c42e5aac5ba805825da76410c181273ba90b1 (v7.0.1)
- actions/create-github-app-token @f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc (v3.4.0)
- actions/upload-artifact   @cf430e030ddbb5b0abf93d22962f4752f3646cd9 (v7.0.2)

（SHA 于 2026-12-18 经 GitHub API 解析自官方 release tag。）

### A3. 工作流权限 — PASS（1 项记录在案的偏离）

- backup.yml / validate.yml: `contents: read`（符合任务书 6.4）
- watchdog.yml: `actions: read + contents: read` — 只读偏离，
  用于满足任务书 §10 的"连续两次失败/12h 无成功"检查；
  不具备任何写能力。理由已在 ARCHITECTURE.md §7 记录。

### A4. 秘密承载工作流与 PR 隔离 — PASS

backup.yml 无 pull_request 触发（grep 唯一命中为第 9 行注释）；
validate.yml 无任何 Secret 引用，fork/PR 上无凭据可泄。

### A5. checkout 凭据持久化 — PASS

backup.yml(3) / validate.yml(1) 全部 `persist-credentials: false`;
watchdog.yml 无 checkout 步骤。

### A6. 凭据处理路径 — PASS（1 项设计说明）

- SSH 私钥: 环境变量 → 0600 文件（0700 run 目录）→ GIT_SSH_COMMAND
  引用文件路径；进程参数中无密钥内容；退出即删。
- GitHub Token: 环境变量 → git credential-store 文件（0600，退出即删）；
  git-auth.sh:69 将 token 写入该文件属 credential-store 标准机制，
  文件从不被打印/上传。
- 全部脚本无 `set -x`；无 echo $GH_TOKEN / $CODEUP_SSH_PRIVATE_KEY
  （仅存在"未设置"报错，不含值）。

### A7. SSH 主机信任 — PASS

StrictHostKeyChecking=yes + 仓库内 pinned known_hosts；
无 accept-new / strict=no 弱模式；keyscan 未被盲信（锚定于
svrnas15 既有信任条目，交叉验证过程记录于文件头注释）。

### A8. 目标写入防护 — PASS（逻辑测试覆盖）

白名单双端强制（schema + policy + config.py 三层）；
`<id>-backup` 命名模式、owner 运行时注入并做字符校验、
API 私有性/归属/安装可达性校验、首推空仓库规则、
push refspec 严格限定 heads/tags —— tests/ 22+ 项断言覆盖
（含 refs/changes 排除、删除传播、篡改检测）。

### A9. 测试证据

tests/run-all.sh 全量通过（2026-12-18）:
test-config 11/11, test-mirror 7/7, test-verify 4/4, test-restore 4/4。

## 运行期待办（POC 阶段复验）

1. 真实 run 日志抽查: 确认无 token/URL-with-cred 出现在 Actions 日志
   （git push 失败输出重点检查）。
2. Codeup 只读身份实测"可读三仓/不可推"（CREDENTIAL-SETUP §1.6）。
3. GitHub App 权限页截图核对（仅 Contents RW + Metadata R）。
4. 首次真实备份后用备份仓库做一次独立恢复演练（RESTORE 流程）。
