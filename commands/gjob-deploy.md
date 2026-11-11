---
description: 部署 dev（后端、前端、管理端、帮助文档），并逐项核对部署确实生效。必须写明部署哪个，如 /gjob-deploy 后端，或 /gjob-deploy 前端 管理端
argument-hint: "<后端|前端|管理端|帮助文档，可多个；可写「要包含 PR #561」>"
allowed-tools: Bash(gh api:*), Bash(gh pr view:*), Bash(aws ecs describe-services:*), Bash(aws ecs list-tasks:*), Bash(aws ecs describe-tasks:*), Bash(aws ecs describe-task-definition:*), Bash(aws codepipeline get-pipeline-state:*), Bash(aws codepipeline get-pipeline-execution:*)
---

# gjob-deploy

用途：把 dev 分支的最新提交部署到 dev 环境，并**核对部署真的生效**。
参数：`$ARGUMENTS` 是一段提示词，**必须说明部署哪些**，可以写多个：

| 你写 | 部署目标 | 部署的是 |
|---|---|---|
| 后端、`backend` | `backend` | 仓库 `good7ob/backend` 的 `dev` 分支最新提交（构建镜像并更新 ECS） |
| 前端、`front-web`、`frontend` | `frontend` | 仓库 `good7ob/front-web` 的 `dev` 分支最新提交（构建后同步 S3 并刷新 CloudFront） |
| 管理端、`front-admin`、`admin` | `admin` | 仓库 `good7ob/front-admin` 的 `dev` 分支最新提交（同上） |
| 帮助文档、`html` | `html` | 仓库 `good7ob/html` 的 `main` 分支里的 `zh/pc/help`，同步到 dev 文档桶并刷新 CloudFront（不删除桶里别的内容） |

也可以写「要包含 PR #561」或某个提交号，用来确认你要的改动已经在 dev 分支上。
写平台：是（触发 dev 部署）。依赖：`tools/deploy/deploy-dev.sh`、`aws`、`gh`（prd-0121 FP-11）。
**部署一律用 `tools/deploy` 里的脚本，不用 GitHub Actions。** 你输入这个命令，就是明确要求部署。
注意：dev 后端部署会让服务停机约 2 分钟，且当前正式域名指向 dev。

## 0. 确定目标

- 从提示词里取出要部署的目标。**没有写明目标就停止并询问**，不要默认部署全部。
- **绝不能不带参数运行部署脚本**：它不带参数时会同时部署后端、前端、管理端三个。
- 想部署的是某个功能分支、而不是 dev 分支：说明流水线只构建 `dev` 分支，请先合并到 dev（`/gjob-pr-merge`），停止。

## 1. 确定要部署的版本（流水线目标）

对每个要部署的流水线目标，取得此刻 dev 分支的最新提交 `T`：`gh api repos/good7ob/<仓库>/branches/dev --jq .commit.sha`，并查看它的提交说明。
- 把「将部署 `T`（提交说明）」告诉使用者。
- 提示词指明要包含某个 PR 或提交 `X`：用 `gh api repos/good7ob/<仓库>/compare/<X>...<T> --jq .status` 判断，结果是 `ahead` 或 `identical` 才说明 `T` 包含 `X`；否则说明它还没到 dev 分支，**停止**，不要部署。PR 号先用 `gh pr view <号> --json mergeCommit,state` 换成合并提交，没有合并就停止。
- 帮助文档目标没有这一步，部署的是 `good7ob/html` 的 `main`；说明这一点即可。

## 2. 触发前检查

1. 流水线目标：`aws codepipeline get-pipeline-state --name good7ob-<backend|frontend|admin>-pipeline-dev --region ap-northeast-1`。**任何一个阶段的最近执行是 `InProgress`**：说明有部署正在进行（可能是别的会话），**停止**，不要叠加触发。
2. 记下部署前的状态，用于部署后对比：
   - 后端：运行中容器的镜像标签（`aws ecs list-tasks` → `describe-tasks`，集群 `good7ob-cluster-dev`，服务 `good7ob-service-dev`）和当前任务定义版本。
   - 前端、管理端：流水线上一次成功执行的源码版本。
3. 部署后端前，把停机约 2 分钟、正式域名指向 dev 这两点告诉使用者（使用者已明说要部署，不需要再次询问）。

## 3. 触发

在后台运行（只传使用者明说的目标，按顺序一次一个脚本调用）：
`cd /Users/yangjian/Documents/work/good7ob/tools/deploy && ./deploy-dev.sh <目标> [<目标>...]`，输出写到临时文件。
- 部署通常要几分钟，用等待命令结果的方式等，不要 `sleep` 轮询。
- 记下输出里每个目标的 `execution <执行编号>`。
- **脚本的退出码不可信**：它只看流水线最新一次执行的状态，构建失败时可能仍然退出 0，别的会话同时部署时还可能读到别人的状态。下一步必须逐项核对。

## 4. 核对（逐目标，全部通过才算部署成功）

**流水线目标（后端、前端、管理端）**
1. **执行成功且版本对**：`aws codepipeline get-pipeline-execution --pipeline-name good7ob-<…>-pipeline-dev --pipeline-execution-id <编号>`，状态 `Succeeded`，源码版本 `R`（`artifactRevisions[0].revisionId`）**包含 `T`**（同样用 `gh api …/compare/<T>...<R>` 判断 `ahead` 或 `identical`）。
   - 状态是 `Superseded`（被更新的执行取代）：改看最新一次执行，它成功且版本包含 `T` 就算数。
   - 状态是 `Failed` 或 `Stopped`：报告失败的阶段和错误信息（脚本输出里的 `error:` 行），停止，**不要重试**。
2. **后端另外要核对**：
   - `aws ecs describe-services --cluster good7ob-cluster-dev --services good7ob-service-dev --region ap-northeast-1`：`deployments` 只剩一个 `PRIMARY`，`rolloutState = COMPLETED`，`runningCount = desiredCount`。
   - 运行中容器的镜像标签（就是提交号）**包含 `T`**，并且和部署前不同。镜像还是旧的，说明部署后被静默回滚了。
3. **前端、管理端**：只能确认流水线成功、版本包含 `T`，以及地址能访问（前端 `https://drv26rlzex3r4.cloudfront.net`、管理端 `https://d33bvco0dkxvuo.cloudfront.net` 返回 200）。**返回 200 只说明站点可访问，不能证明页面已经是新版本**（可能有缓存），要在汇报里写明。

**帮助文档**：脚本输出里出现 `[html] SUCCEEDED`，且 `https://docs-dev.good7ob.com/dev/zh/pc/help/index.html` 返回 200；同样不能证明内容已刷新。

任何一项不通过：报告现象，停止，**不自动重试部署，不自行回滚**。

## 5. 冒烟

- 后端：请求 `https://api-dev.good7ob.net/api/v1/ping`，期望 200。使用者给了要验证的接口时，再用 `~/.good7ob/config.json` 里的 `apiKey` 作为 `Authorization: Bearer` 调用一次，**不要打印密钥**，结果如实记录。
- 使用者没有给接口：写「没有可对应的接口验证」，不要自己编一个。
- 前端、管理端、帮助文档：带登录的页面实测超出本命令范围，汇报里写「页面未验证」，除非使用者另外要求。

## 6. 汇报（中文）

按目标逐个写：
- 部署的提交 `T`（与提交说明）；部署前后的版本对比。
- 逐项核对结果：流水线、版本是否包含 `T`、ECS、镜像、地址可访问、冒烟，每项通过或不通过。
- **没验证到的**（页面是否真的更新、带登录的功能等）。
- 部署期间是否发现别的部署、是否被更新的执行取代。

## 规则

- 不用 GitHub Actions；不无参数运行部署脚本；只部署使用者明说的目标。
- 失败不重试、不回滚；不改基础设施；不打印任何密钥或凭据。
- 汇报用中文。
