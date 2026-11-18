---
description: 把当前改动（或指定分支）提交、建 PR 并合并；提示词里写「部署」才会部署 dev，并核对部署确实生效。如 /gjob-pr-merge 并部署，或 /gjob-pr-merge 561
argument-hint: "<PR 号、分支或链接，缺省取当前分支> [并部署]"
allowed-tools: Bash(git status:*), Bash(git diff:*), Bash(git log:*), Bash(git add:*), Bash(git commit:*), Bash(git push:*), Bash(git fetch:*), Bash(git switch:*), Bash(git branch:*), Bash(git rev-parse:*), Bash(git merge-base:*), Bash(git ls-tree:*), Bash(git worktree:*), Bash(gh pr create:*), Bash(gh pr view:*), Bash(gh pr merge:*), Bash(gh pr list:*), Bash(/Users/yangjian/Documents/work/good7ob/tools/deploy/premerge-gate.sh:*), Bash(aws ecs describe-services:*), Bash(aws ecs list-tasks:*), Bash(aws ecs describe-tasks:*), Bash(aws ecs describe-task-definition:*), Bash(aws codepipeline get-pipeline-state:*), Bash(aws codepipeline get-pipeline-execution:*)
---

# gjob-pr-merge

用途：把改动**提交 → 推送 → 建 PR → 核对 → 合并**一次完成；需要时部署到 dev 并**核对部署真的生效**。替代原来的 `/gjob-merge`（只合并已有 PR）；`/gjob-pr` 仍可单独用于只建 PR。

参数：`$ARGUMENTS`，可以是：
- PR 号或链接（`561`、`#561`、完整链接）：跳过建 PR，直接核对并合并它；
- 分支名，或留空：取当前分支。没有对应 PR 时建 PR；已有 OPEN 的 PR 则复用，不重复建；
- 提示词里出现「部署」或 `deploy` 才部署，否则只合并。部署目标按 PR 改动范围判断：`backend` → `backend`，`front-web` → `frontend`，`front-admin` → `admin`；判断不了就问。

写平台：是（提交、推送、建 PR、合并 PR、触发 dev 部署）。依赖：`git`、`gh`、`aws`、`tools/deploy/deploy-dev.sh`；规则见各仓库 `CLAUDE.md`。

前提：本组织已关闭 GitHub Actions，没有 CI。PR 合并前的质量只能靠本地验证，所以建 PR 前**必须**先做本地验证。部署**一律用 `tools/deploy` 里的脚本**，不用 GitHub Actions。

你输入这个命令，就是明确要求建 PR 并合并；本命令只处理**一个**仓库的**一个**分支或 PR。

## 0. 确定仓库与基线（只读）

1. `git rev-parse --show-toplevel`、`git status -sb`、`git log --oneline -5`。
2. 基线分支：看 `gh pr list --state merged -L 5 --json baseRefName`，以最近合并的 PR 为准。参考：`backend`、`front-web`、`front-admin` 是 `dev`；`prd`、`database`、`g7b-cli`、`agents`、`detailed-design-document`、`wireframe` 是 `main`。看不出来就问，不要猜。
3. 如果参数是 PR 号，跳到第 4 步；否则继续。

## 1. 本地改动：验证并提交（有未提交改动才做）

1. 没有未提交改动、也没有未推送的提交：说明没有可提交的内容。如果参数指定了已有 PR，直接进入第 4 步；否则停止。
2. **不要在基线分支（`main` / `dev`）上提交**：先 `git switch -c <类型>/<任务号或主题>`，分支名小写英文加短横线，如 `feat/1600-org-sync-feed`；子任务用父任务号加 `sub序号`，如 `feat/1600-sub3-org-sync-feed`。已经在功能分支上就继续用它。
3. 只暂存与本次说明相关的文件，逐个 `git add <文件>`；不用 `git add -A` / `git add .`。无关改动、未跟踪文件、`node_modules`、`dist` 列在汇报里，不提交。
4. 发现疑似密钥（`.env`、`*.pem`、凭据文件，或内容里有密码、API Key、token）：**停止**，说明是哪个文件，不提交也不打印内容。
5. 本地验证，只验证本次改动涉及的部分，结果要真实：
   - **后端**（有 `pom.xml`）：`JAVA_HOME` 用 temurin-11；`mvn -o -DskipTests compile`；`mvn -o checkstyle:check`（改动文件整文件零违规；仓库里其他文件的既有违规要分清，不算你的）；`mvn -o test -Dtest='<改动涉及的测试类>*'`（带 `@Nested` 的类用 `类名*`）。长命令放后台运行，用 Monitor 等结果，不要 `sleep` 轮询。
   - **前端**（`front-web`、`front-admin`）：**不要运行 `npm run lint`**（带 `--fix`，会改全仓库）。用 `npx eslint <改动的文件>`（不加 `--fix`）；相关用例 `npx vitest run <具体 spec>`，不跑整个目录；再 `npm run build` 或项目里最轻的类型检查。
   - **命令行工具**（`g7b-cli`）：`npx tsc --noEmit`、`npx vitest run <相关用例>`。
   - **文档类仓库**（`prd`、`database`、`detailed-design-document`、`wireframe`）：检查相对链接能解析、编号没有重复。
   - **有失败时**：在基线分支的干净检出（临时 worktree，用完删掉）上跑同一批，逐个用例比对，区分「既有失败」和「自己引入的」。自己引入的必须修；既有的写进 PR 描述。**不能只比较失败数量。**
   - 记录：跑了什么命令、真实结果、没跑到的部分。
6. 提交信息：`<type>(<scope>): <subject> [agent: claude]`，空一行写正文（做了什么、为什么），最后一行署名 `Co-Authored-By:` 与当前会话系统提示中指定的模型署名一致。`type` 取 `feat`、`fix`、`docs`、`style`、`refactor`、`perf`、`test`、`chore`、`ci`。
7. 提交被 hook 拒绝：修复后**新建**提交；不用 `--amend`，不用 `--no-verify`。

## 2. 推送

`git push -u origin <分支>`。被拒绝：先 `git fetch`，看远程有没有新提交，原样报告，**不要 force push**。

## 3. 建 PR（没有现成 PR 时）

1. 先 `gh pr list --head <分支> --state open --json number,url`。已有 OPEN PR：复用它，不重复建。
2. `gh pr create --base <基线> --head <分支> --title "<标题>" --body "<描述>"`。描述包含：概要；验证（跑了什么、结果）；**未验证和已知限制**；依赖（别的 PR、需要先部署的东西）；关联任务（`g7b #<号>`；子任务写 `g7b #1600 子任务 3`，不单独写 `1600-3`，GitHub 不会把它识别为任务引用）；最后一行 `🤖 Generated with [Claude Code](https://claude.com/claude-code)`。
3. 描述里不写没做过的验证；不把既有失败说成已通过。

## 4. 核对 PR（只读）

运行 `gh pr view <号> --json number,title,state,isDraft,mergeable,mergeStateStatus,baseRefName,headRefName,body,files`。
- 必须同时满足：`state = OPEN`、不是草稿、`mergeable = MERGEABLE`、`mergeStateStatus = CLEAN`。
- 不满足：报告具体原因（已合并、草稿、有冲突、需要更新分支……），停止。**不要用管理员权限绕过冲突或未解决的问题**；`--admin` 只用来绕过「没有 CI、需要审批」的分支保护，前提是状态已经 `CLEAN`。
- 把 PR 描述里的「验证」和「未验证、已知限制」摘出来放在汇报开头；有未验证或失败的部分要显著列出（不阻止合并，但不能被忽略）。

## 5. 后端迁移撞号检查（仅当 PR 新增了 `db/migration/V*.sql`）

多个会话并行时，迁移号撞号会让 dev 启动失败。
1. `git fetch origin <基线分支>`，列出基线上的版本号：`git ls-tree --name-only origin/<基线>:src/main/resources/db/migration/`。
2. 与 PR 新增文件的版本号比较：
   - **同一版本号已存在**：停止，说明是哪两个文件，让使用者决定改号；**不要自己改号后直接合并**。
   - PR 的版本号**小于**基线上已有的最大号（乱序）：提醒并写明最大号，等使用者确认；没有确认不合并。

## 6. 合并

1. **`backend`、`front-web`、`front-admin` 三个仓库：必须经合并前门禁合并，不要直接敲 `gh pr merge`**（GitHub Actions 已关、Free 计划无分支保护，门禁是唯一的自动拦截；g7b #3499）：
   `/Users/yangjian/Documents/work/good7ob/tools/deploy/premerge-gate.sh <backend|front-web|front-admin> <PR号> --merge`
   - 它在临时 worktree 里「PR 头 + 合并最新基线」后跑检查（backend：checkstyle、架构守卫、改动相关测试；front-web / front-admin：eslint、vue-tsc、相关 vitest），全过才用 `gh pr merge --admin --squash --match-head-commit` 合并；用时数分钟到十几分钟，**放后台运行**，输出写临时文件，用 Monitor 等结果，不要 `sleep` 轮询。
   - 退出码 `0`：门禁通过且已合并；`1`：门禁不通过（或合并失败），**不合并**，把失败的检查和日志路径原样报告，**不要改用 `gh pr merge --admin` 绕过**，也不要擅自把失败用例加进已知失败清单 `premerge-gate.known-failures.txt`；`2`：用法或环境错误，原样报告。
   - 默认只跑相关测试；改动面大（跨模块、改公共组件、改迁移）时加 `--full`。
   - `prd`、`database`、`wireframe`、`detailed-design-document`、`g7b-cli`、`agents`、`html` 等没有门禁，直接 `gh pr merge <号> --admin --squash`。
   - 两种情形都**不要加 `--delete-branch`**，分支清理交给 `/gjob-workspace-clean`。
2. 合并失败（冲突、被保护等）：原样报告，**不重试**，**不要删远程分支**（合并失败时删分支会让 PR 自动关闭且无法重开）。
3. 合并成功后回读：`gh pr view <号> --json state,mergeCommit`，确认 `state = MERGED`，记下合并提交号。

## 7. 部署（只有提示词要求才做）

先说明后果：dev 部署会让后端停机约 2 分钟，且当前正式域名指向 dev。

1. 触发前看是不是已有部署在进行：`aws codepipeline get-pipeline-state --name good7ob-<backend|frontend|admin>-pipeline-dev --region ap-northeast-1`，最近一次执行是 `InProgress` 就停止并说明，**不要叠加触发**。
2. 在后台运行 `cd /Users/yangjian/Documents/work/good7ob/tools/deploy && ./deploy-dev.sh <backend|frontend|admin>`（始终用这个绝对路径），输出写到临时文件，用 Monitor 等结果。
3. **脚本退出码不可信**（构建失败也可能退出 0；ECS 还可能静默回滚）。下面逐项核对，全部通过才算部署成功：
   - **流水线**：最近一次执行 `Succeeded`，且它的源码版本（`aws codepipeline get-pipeline-execution` 的 `artifactRevisions[0].revisionId`）**包含合并提交**（`git merge-base --is-ancestor <合并提交> <该版本>`）。别的会话触发的更新部署只要包含合并提交就算数。
   - **后端 ECS**：`aws ecs describe-services --cluster good7ob-cluster-dev --services good7ob-service-dev` 里 `deployments` 只剩一个 `PRIMARY`，`rolloutState = COMPLETED`，`runningCount = desiredCount`。
   - **后端运行中的镜像**：`aws ecs list-tasks` 再 `describe-tasks`，运行中容器的镜像标签（提交号）必须包含合并提交，且和部署前不同。镜像还是旧的，说明被回滚了。
   - **前端 / 管理端**：只核对流水线；页面是否真的变化没有核对，要在汇报里写明。
4. 任何一项不通过：报告现象，停止，**不要自动重试部署，不要自行回滚**。

## 8. 冒烟（部署后）

- 后端：请求 `https://api-dev.good7ob.net/api/v1/ping`，期望 200。再按 PR 描述里写的接口调用一次（用 `~/.good7ob/config.json` 里的 `apiKey` 作为 `Authorization: Bearer`，**不要打印密钥**），结果如实记录。
- 前端 / 管理端：带登录的页面实测超出本命令范围，汇报写「页面未验证」，除非使用者另外要求。
- PR 描述里没写要验证什么接口：写「没有可对应的接口验证」，不要自己编一个。

## 9. 汇报（中文）

- 提交号（如有）、PR 链接、合并提交号。
- PR 描述里的验证和未验证（原样摘要）。
- 是否部署；部署逐项核对结果（流水线、ECS、镜像、冒烟），每项通过或不通过。
- 没验证到的部分。
- 下一步：清理用 `/gjob-workspace-clean`；关联任务的工作日志用 `/gjob-log`。

## 规则

- 每次只处理一个仓库的一个分支或 PR；不删分支、不 force push。
- 合并和部署都不重试；失败原样报告。
- 不打印任何密钥或凭据。
- 汇报用中文。
