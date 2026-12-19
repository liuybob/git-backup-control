# GIT-BACKUP-01 P0 现场评估报告

- 调查日期: 2026-12-18 (UTC)
- 调查主机: svrnas15 (100.64.8.15 / 192.168.0.15)
- 调查方式: 只读。未修改任何业务仓库 remote、工作区、分支或远端状态。
- 调查者: Claude Code (受 GIT-BACKUP-01 任务书 P0 授权)
- Codeup 认证途径(调查用): svrnas15 root 默认 SSH 身份 `id_rsa`
  → Codeup 账号 **hi30925842@aliyun.com**(日常开发账号, 仅本次只读调查使用,
  备份系统不得复用, 见 P2)

---

## 1. 三项目确认结论

| 项目 | Codeup 仓库 | 状态 |
|------|------------|------|
| PAOS | `git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb-aidev-paos.git` | ✅ 已确认 |
| Becenweb | `git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb.git` | ✅ 已确认 |
| Becenprd | `git@codeup.aliyun.com:634e78d90e55ca7465983587/Becenprd.git` | ✅ 已确认(用户供 URL), 但**仓库为空**(见 §6.1) |

> 2026-12-18 更新: B1 已由用户提供仓库地址解除。注意仓库名为大写
> `Becenprd`(Codeup 路径区分大小写, 此前小写探测因此落空)。

两仓库均属同一 Codeup 组织 `634e78d90e55ca7465983587`, 地址取自本地仓库真实
remote 配置(非猜测), 并经 `git ls-remote` 实际连通验证。

---

## 2. PAOS 仓库档案

| 项 | 值 |
|----|----|
| 远端地址 | `git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb-aidev-paos.git` |
| 默认分支 | `main` (HEAD symref 验证) |
| 远端分支 | 仅 `main` = `eb0bceb490f722d061a17c210c6f8bc07958fedf` |
| 远端 Tags | 无 |
| 远端特殊 refs | 无 (无 refs/changes) |
| 本地检出 | `/root/paos-checkout`, HEAD `d8e079bf…` (main) |
| 本地工作区 | 干净 (0 修改/未跟踪) |
| 本地 vs 远端 | 本地落后: 本地 origin/main 过期于 d8e079b, 远端已前进到 eb0bceb。本地无未推送提交。备份源=远端, 不受影响 |
| 最近 10 提交 | d8e079b feat: M2-R R2 常驻研发执行器… / fa80ed1 M2-R R2 研发派发道… / c3a8835 M2-R R1 固化研发 canary 编排 / 2236eab docs: admit first batch… / af79cb0 rtr b-class routing u3 / 309a59a m1-a2 worktree bridge u2 / 79c7359 m1-a1 command policy u1 / f88c1a0 d10 final closeout COMPLETE / e4936d9 d10 bearer rotation / bd91316 d10 auth path attestation |
| 仓库规模 | 53 commits / 575 blobs / pack 3.35 MiB (.git 3.6 MB) — 小型仓库 |
| Shallow | 否 |
| Git LFS | 否 (`.gitattributes` 无 filter=lfs) |
| Submodule | 否 (无 .gitmodules) |

---

## 3. Becenweb 仓库档案

| 项 | 值 |
|----|----|
| 远端地址 | `git@codeup.aliyun.com:634e78d90e55ca7465983587/becenweb.git` |
| 默认分支 | `master` (HEAD symref 验证) |
| 远端分支 (7) | `master` = b37f7c2… / `backup/stash-0-2026-08-15` = 637081a… / `fix/issue-19-revoke-consumer-ddxt-read` = bf34822… / `release/auto-delivery-crm` = 0305e1d… / `release/c35-product-display-standards` = 7ef5391… / `release/chat-m4a-foundation-20260910` = 3933f1d… / `release/chat-supervise-readonly-view` = 70be914… |
| 远端 Tags (1) | `prod-anchor-2026-11-26` = c8d6636… (annotated, peeled 73c17b1…) |
| 远端特殊 refs | **refs/changes/* 共 204 条**(Codeup 合并请求引用, N/N + N/head + N/target/N 三种形态, 覆盖 MR #1–#70) |
| 本地检出 | `/mnt/nas15/nas100/source/becenweb`, HEAD `b37f7c2` = 远端 master (master 无未推送提交) |
| 本地工作区 | **157 个脏文件** — 与 PAOS R-027 报告"B1 svrnas15 dirty 157 机器化保护"记录一致, 属受保护的在制品状态, 未做任何改动 |
| 本地分支 | 30 个, 其中 **23 个为本地独有**(work/*, chore/*, p1a-backup, release/c33-*, release/c34-*, worktree-rbc-auth-module 等) — 不在远端, 不在备份范围(备份源=远端), 见 §5.2 |
| 本地 Tags | 5 个, 其中 4 个本地独有(archive/backup-stash-1/2/3, svrnas18-bc) |
| 最近 10 提交 | b37f7c2 feat(auth)+docs: 受控测试账号密码登录门控 / e286b83 fix(rbac): P0 切断 STAFF→ADMIN 角色继承 / a39e1d5 fix(rbac+quote-upload) D-5/D-6 / 82e7136 chore(openspec) 归档 / f446e3f fix(products) B0 验收期热修 / 898176f feat(products) B0 审批工作流 / 6c3e154 feat(users) B0 角色授权收口 / 8a7c255 chore(evidence) 四泳道证据 / 1cdb8b2 chore(openspec) 归档 webhook / 086a877 feat(products) C7 甲 Phase 1 |
| 仓库规模 | master 878 commits / 8221 blobs(本地全对象) / pack 59.19 MiB(.git 磁盘 401 MB, 含大量松散对象与 stash) |
| Shallow | 否 |
| Git LFS | 否 |
| Submodule | 否 |

---

## 4. 敏感信息检查结果

方法: 全历史 blob 扫描(8221+575 个 blob, 模式: PEM 私钥头 / AKIA / LTAI /
ghp_ / github_pat_ / sk- / JWT / 凭据赋值语句), 结果只登记路径与模式,
不输出任何凭据值。

### 4.1 PAOS — 无真实凭据风险 ✅

29 个 blob 命中全部为**治理扫描器的故意测试夹具**(`tests/governance/patch-pipeline.test.ts`):
`AKIAIOSFODNN7EXAMPLE`(AWS 官方文档示例密钥)、2 行假 PEM(`MIIEow`)、
`sk-abcdefghij…` 假 key, 属"敏感信息→全拒"测试用例的样本数据。
判定: 可安全镜像, 无历史泄露风险。

### 4.2 Becenweb — 存在已登记的历史泄露, 轮换完成状态未确认 ⚠️

仓库内已有用户自己的治理台账:
`docs/engineering/security-credential-rotation.md`(2026-09-28 P0 安全清理),
明确记载"git 历史中仍可检出, 下列凭据必须视为已泄露, 逐一人工轮换":

| # | 凭据 | 历史存在位置 | 台账判定 |
|---|------|-------------|---------|
| 1.1 | PostgreSQL `supabase_admin` 共享密码 | `.tbls.yml`, `build-context.sh`, `backend/.env.test`, `dba/` 文档 | 高优先级轮换 |
| 1.2 | 云端 Supabase 测试库密码 | `dba/` 文档 | 轮换 |
| 1.3 | GitHub PAT `ghp_6Xkc…UqZo` | `.mcp.json.sb`(提交 363028a 进入, 53d46ad redact 删除)及 `dba/`、`docs/archive/` | 高优先级 revoke |
| 1.4 | 后端 JWT 签名密钥 | `backend/.env.backup`(历史提交 436cff1/a335a44) | 高优先级轮换 |
| 1.5 | Supabase anon/service keys | 文档与配置 | 轮换 |

本次扫描独立复核: ghp_ token(40 字符真实格式)所在提交 **363028a 确认在
master 历史可达** → 若镜像原始历史, 该 token 将随历史复制到 GitHub 备份仓库。
JWT 签名密钥等同理。

台账 §4"轮换后检查清单"三个勾选框均为未勾选状态 → **轮换是否已实际执行未获确认**。

另: 本地对象库存在 3 个不可达 JWT blob(stash 残留), 备份源为远端,
不会进入备份, 无需处理。

### 4.3 处置要求(按任务书 2.3)

- 不重写历史(禁止)。
- **需用户确认**: 上述 1.1–1.5 是否已完成撤销/轮换。
- 未轮换项: GitHub 私有仓库 + GitHub App 最小权限安装 + 无协作者的前提下,
  复制原始历史的增量风险可控, 但**该决策必须由用户明确做出**;
  推荐路径 = 先完成 revoke/轮换, 再启用正式同步(项目 enabled 本就默认 false,
  不冲突)。

---

## 5. 范围与差异登记

### 5.1 refs/changes/* 排除决策(任务书 7.2)

备份推送范围限定 `refs/heads/* + refs/tags/*`。Codeup 的 204 条 refs/changes/* 
(未合并 MR 的 head/target 提交)不在备份范围。后果: 仅存在于未合并 MR 中的
提交无异地副本。登记为**已接受的范围决策**(分支+Tag 才是主仓库权威内容)。

### 5.2 本地独有内容不在备份范围(任务书 2.2)

- becenweb 本地 23 个独有分支 + 4 个独有 tag: 属 svrnas15 工作区在制品,
  Codeup 上不存在。若其中含需长期保全的内容, 应由用户日常正常推送到
  Codeup(业务操作, 非本备份系统职责)。
- PAOS 本地落后于远端: 无本地独有提交, 无缺口。

### 5.3 工具现状

- svrnas15 未安装 `gh` CLI(本机无 GitHub 登录态可用; GitHub 侧操作全部转
  用户账号执行, 符合任务书授权边界)。
- 未安装 `git-lfs` — 两仓库均未使用 LFS, 备份链路不需要;
  CI 镜像脚本按 LFS NOT APPLICABLE 处理并留探测逻辑。

---

## 6. 阻塞项与技术风险

### 6.1 ✅ B1 — 已解除(2026-12-18 用户确认): 仓库存在但为空

用户提供地址 `git@codeup.aliyun.com:634e78d90e55ca7465983587/Becenprd.git`,
经 ls-remote 与 mirror clone 实测验证:

| 项 | 值 |
|----|----|
| 仓库存在性 | ✅ 存在(认证可读, 非 path-not-found) |
| 分支 / 提交 / Tags | **0 / 0 / 0** — `git clone --mirror` 明示 "empty repository" |
| 预设默认分支 | `master`(HEAD symref 指向未创建的 refs/heads/master) |
| 特殊 refs / LFS / Submodule | 无(空仓库) |
| 敏感信息 | 无对象可扫 |

结论与影响:
- config/projects.yml 已填入真实 URL, `enabled: false` 不变。
- **该仓库目前没有任何内容可备份**——/becenprd 生产栈的配置
  (docker-compose/haproxy/patroni/pgbackrest/runbooks)尚未纳入版本控制。
  将内容推入该仓库属业务侧操作, 本备份任务不代做。
- verify 逻辑已加 `EMPTY` 状态: 空源仓不产生虚假 PASS。
- 业务侧首次推送后, 本备份系统即可按常规流程接入(POC → enable)。

历史排查记录(2026-12-18 上午, 供追溯):

| 排查点 | 结果 |
|--------|------|
| svrnas15 全盘 `.git` 枚举(/root /opt /srv /home /mnt/nas15 /becenprd) | 无 becenprd 仓库 |
| `/becenprd`(生产 Supabase/PG 栈主目录: patroni/haproxy/pgbackrest/supabase/rustfs) | 非 git 仓库, 全目录无 codeup 引用; 属**生产运行时**而非源码仓库 |
| `/mnt/nas15/becenprd`(backup-staging/rustfs/smoke) | 非 git 仓库(S3 异地备份产物目录, cron `/becenprd/bin/s3-offsite-backup.sh` 每日生成) |
| Codeup org `634e78d90e55ca7465983587` ls-remote 探测: `becenprd` / `becenweb-aidev-prd` / `becen-prd` | 全部 "Repository path not found"(同账号对 becenweb/paos 可读, 方法有效) |
| PAOS 文档(reports/docs/AUTHORIZATION_LEDGER)中 becenprd 语义 | 均指生产环境("Becenweb/Becenprd 禁区"), 无仓库地址记载 |
| nas110 (100.64.8.4 / 192.168.0.110)、vultr (100.64.8.3) | 无 becenprd 克隆(vultr /opt 仅 paos-feishu-adapter 等服务部署) |
| 会话历史/交付报告/运行手册 | 无地址记载 |

**待用户裁决的选项**:
(a) Becenprd 有 Codeup 仓库但本账号不可见/在另一组织 → 提供准确 SSH URL;
(b) Becenprd 从无代码仓库(生产配置从未入库) → 是否为其建仓属业务侧决策,
    超出本备份任务"不修改业务项目"边界, 需用户先行建仓并明确纳入;
(c) Becenprd 暂不纳入 → 配置保留 `enabled: false`, 其余两项目先行。

P0 结论: PAOS / Becenweb 通过现场核验, 可进入后续阶段;
Becenprd 停止正式接入(任务书 2.1 要求), 不影响其余工作推进。

### 6.2 ⚠️ B2 — becenweb 凭据轮换确认(§4.3)

### 6.3 ⚠️ B3 — Codeup 只读身份与 Hosted Runner 兼容性待 POC 验证

- 专用只读 SSH 身份(服务账号/部署密钥)未创建 — 需用户在 Codeup 操作;
- Codeup 若启用 IP 白名单, GitHub Hosted Runner(Azure 出口 IP)能否访问
  需在 POC 实测; 不得以关闭白名单方式绕过(任务书 5.2)。
- Codeup SSH Host Key 固定: svrnas15 `~/.ssh/known_hosts` 已有
  codeup.aliyun.com 条目(可信来源待 P2 用官方公布的 host key 交叉核验后
  写入控制仓库 `config/known_hosts`)。

### 6.4 ⚠️ B4 — GitHub 侧全部待用户账号操作

gh CLI 未安装 + 任务书授权边界 → 控制仓库创建、三个私有备份仓库创建、
GitHub App `becen-git-backup` 创建安装、Secrets 写入, 均出具体操作说明由
用户执行(见后续阶段交付)。

---

## 7. GitHub 目标仓库命名建议

| 项目 | 建议目标仓库名 | 可见性 |
|------|--------------|--------|
| PAOS | `paos-backup` | Private |
| Becenweb | `becenweb-backup` | Private |
| Becenprd | `becenprd-backup` | Private (待 B1 解除后启用) |

命名保持与源仓库名对应关系直观; 不使用源仓库原名以免混淆主从关系。

---

## 8. 后续执行方案

1. **P1 控制仓库 `git-backup-control` 本地构建** — 不受任何阻塞项影响, 立即执行。
2. **P2 配置** — projects.yml 三项目占位(paos/becenweb 经 P0 核验可填真实
   URL 指纹, becenprd 保持占位+enabled:false); SSH 身份/App 仅出操作手册。
3. **P3 镜像脚本+工作流** — 本地可用夹具仓库完整模拟验证(不触碰真实远端)。
4. **P4 校验/告警、P5 恢复演练框架** — 脚本与工作流先行; 真实演练依赖
   B3/B4 解除。
5. **用户呈报点(一次性集中)**: B1 澄清 + B2 轮换确认 + B3/B4 外部配置。
   在此之前不执行任何对外真实同步(项目 enabled 默认 false, 双重保险)。

---

## 附录 A — 原始取证数据

- becenweb 远端全量 refs(214 条): 调查时快照存于 svrnas15
  `/tmp/p0-becenweb-remote-refs.txt`(临时文件, 报告定稿后随调查环境清理;
  关键数据已摘录进本报告正文)。
- 扫描脚本: `/tmp/p0_secret_scan.py`(只读扫描, 不含不外发任何凭据值)。
- 本报告不含任何凭据明文; 台账中的掩码片段(ghp_6Xkc…)引自用户仓库内
  已有文档。
