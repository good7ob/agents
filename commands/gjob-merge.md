---
description: 合并一个 PR；提示词里写「部署」才会部署 dev，并核对部署确实生效。如 /gjob-merge 561 并部署
argument-hint: "<PR 号或链接，缺省取当前分支的 PR> [并部署]"
allowed-tools: Bash(gh pr view:*), Bash(gh pr merge:*), Bash(gh pr list:*), Bash(git fetch:*), Bash(git log:*), Bash(git merge-base:*), Bash(git ls-tree:*), Bash(git diff:*), Bash(aws ecs describe-services:*), Bash(aws ecs list-tasks:*), Bash(aws ecs describe-tasks:*), Bash(aws ecs describe-task-definition:*), Bash(aws codepipeline get-pipeline-state:*), Bash(aws codepipeline get-pipeline-execution:*)
---

# gjob-merge

用途：合并一个 PR；需要时部署到 dev 并**核对部署真的生效**。
参数：`$ARGUMENTS` 是一段提示词：PR 号或链接（`561`、`#561`、完整链接；不写就取当前分支对应的 PR），以及是否部署。
- **只有提示词里出现「部署」或 `deploy` 才部署**，否则只合并。部署目标按 PR 改动范围判断：`backend` → `backend`，`front-web` → `frontend`，`front-admin` → `admin`；判断不了就问。
写平台：是（合并 PR、触发 dev 部署）。依赖：`gh`、`aws`、`tools/deploy/deploy-dev.sh`；规则见 `CLAUDE.md`（prd-0121 FP-9）。
你输入这个命令，就是明确要求合并；本命令只合并你指定的**那一个** PR。
前提：本组织已关闭 GitHub Actions，没有 CI。部署**一律用 `tools/deploy` 里的脚本**，不用 GitHub Actions。

## 1. 核对 PR（只读）

运行 `gh pr view <号> --json number,title,state,isDraft,mergeable,mergeStateStatus,baseRefName,headRefName,body,files`。
- 必须同时满足：`state = OPEN`、不是草稿、`mergeable = MERGEABLE`、`mergeStateStatus = CLEAN`。
- 不满足：报告具体原因（已合并、草稿、有冲突、需要更新分支……），停止。**不要用管理员权限去绕过冲突或未解决的问题**；`--admin` 只用来绕过「没有 CI、需要审批」的分支保护，前提是状态已经 `CLEAN`。
- 把 PR 描述里的「验证」和「未验证、已知限制」摘出来放在汇报开头；描述里写着有未验证或失败的部分时，要显著列出（不阻止合并，因为你已明确要合并，但不能让它被忽略）。
- 描述里没有任何验证说明：照实写「PR 描述没有验证说明」。

## 2. 后端迁移撞号检查（仅当 PR 新增了 `db/migration/V*.sql`）

多个会话并行时，迁移号撞号会让 dev 启动失败。
1. `git fetch origin <基线分支>`，列出基线分支上 `src/main/resources/db/migration/` 的版本号：`git ls-tree --name-only origin/<基线>:src/main/resources/db/migration/`。
2. 与 PR 新增文件的版本号比较：
   - **同一版本号已存在**：停止，说明是哪两个文件，让使用者决定改号。
   - PR 的版本号**小于**基线上已有的最大号（乱序）：提醒并写明最大号，请使用者确认；没有确认不合并。

## 3. 合并

1. `gh pr merge <号> --admin --squash`（本仓库惯例是 squash）。**不要加 `--delete-branch`**，分支清理交给 `/gjob-clean`。
2. 合并失败（冲突、被保护等）：原样报告，**不重试**，**不要删远程分支**（合并失败时删分支会让 PR 自动关闭且无法重开）。
3. 合并成功后回读：`gh pr view <号> --json state,mergeCommit`，确认 `state = MERGED`，记下合并提交号。

## 4. 部署（只有提示词要求才做）

先说明后果：dev 部署会让后端停机约 2 分钟，且当前正式域名指向 dev。

1. 触发前先看是不是已经有部署在进行：`aws codepipeline get-pipeline-state --name good7ob-<backend|frontend|admin>-pipeline-dev --region ap-northeast-1`，最近一次执行是 `InProgress` 就停止并说明，**不要叠加触发**。
2. 在后台运行 `cd /Users/yangjian/Documents/work/good7ob/tools/deploy && ./deploy-dev.sh <backend|frontend|admin>`（不管当前在哪个工作区，都用这个绝对路径），输出写到临时文件。部署通常要几分钟，用等待命令结果的方式等，不要 `sleep` 轮询。
3. **脚本的退出码不可信**（构建失败也可能退出 0；部署成功后 ECS 还可能静默回滚），下面逐项核对，全部通过才算部署成功：
   - **流水线**：最近一次执行状态 `Succeeded`，并且它的源码版本（`aws codepipeline get-pipeline-execution` 的 `artifactRevisions[0].revisionId`）**包含合并提交**——用 `git merge-base --is-ancestor <合并提交> <该版本>` 判断。部署期间可能有别的会话触发了更新的部署，只要它包含合并提交就算数，不要求完全相等。
   - **后端的 ECS**：`aws ecs describe-services --cluster good7ob-cluster-dev --services good7ob-service-dev` 里 `deployments` 只剩一个 `PRIMARY`，`rolloutState = COMPLETED`，`runningCount = desiredCount`。
   - **后端运行中的镜像**：`aws ecs list-tasks` 再 `describe-tasks`，看运行中容器的镜像标签（就是提交号），它必须包含合并提交，且和部署前不同。镜像还是旧的，说明被回滚了。
   - **前端 / 管理端**：只核对流水线（`Succeeded` 且版本包含合并提交）；页面是否真的变化没有核对，要在汇报里写明。
4. 任何一项不通过：报告现象，停止，**不要自动重试部署，不要自行回滚**。

## 5. 冒烟（部署后）

- 后端：请求一次 `https://api-dev.good7ob.net/api/v1/ping`，期望 200。再按 PR 描述里写的接口调用一次（用 `~/.good7ob/config.json` 里的 `apiKey` 作为 `Authorization: Bearer`，**不要打印密钥**），结果如实记录。
- 前端 / 管理端：带登录的页面实测超出本命令范围，汇报里写「页面未验证」，除非使用者另外要求。
- PR 描述里没写要验证什么接口：写「没有可对应的接口验证」，不要自己编一个。

## 6. 汇报（中文）

- PR、合并提交号。
- PR 描述里的验证和未验证（原样摘要）。
- 是否部署；部署的逐项核对结果（流水线、ECS、镜像、冒烟），每项通过或不通过。
- 没验证到的部分。
- 下一步：清理用 `/gjob-clean`；关联任务的工作日志用 `/gjob-log`。

## 规则

- 只合并指定的那一个 PR；不删分支、不 force push。
- 合并和部署都不重试；失败原样报告。
- 不打印任何密钥或凭据。
- 汇报用中文。
