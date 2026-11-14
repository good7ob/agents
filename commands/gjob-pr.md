---
description: 把当前改动本地验证后提交、推送并开 PR（不合并）。后面可写关联的任务和说明，如 /gjob-pr 关联 #1600，补组织级增量接口；要跳过验证就写「跳过验证」
argument-hint: "[关联的任务号和说明；跳过验证请明说]"
allowed-tools: Bash(git status:*), Bash(git diff:*), Bash(git log:*), Bash(git branch:*), Bash(git rev-parse:*), Bash(git switch:*), Bash(git add:*), Bash(git commit:*), Bash(git push:*), Bash(git fetch:*), Bash(gh pr create:*), Bash(gh pr list:*), Bash(gh pr view:*)
---

# gjob-pr

用途：把当前仓库里的改动，本地验证后提交到新分支、推送并开 PR。**不合并**；合并用 `/gjob-pr-merge`。
参数：`$ARGUMENTS` 是一段提示词，全部可省略：关联的任务号（`#1600`、`g7b #1600`；子任务写「#1600 子任务 3」，给的是 `1600-3` 就改写成这样）、提交类型、这次改动的说明、`跳过验证`。没写的从改动本身推断，推断不出来的不要编。
写平台：是（GitHub：分支、提交、PR）。依赖：`git`、`gh`；规则见仓库 `CLAUDE.md` 与 `~/.claude/rules/common/git-workflow.md`（prd-0121 FP-9）。
背景：本组织已关闭 GitHub Actions，**没有 CI**，PR 合并前的质量只能靠本地验证，所以本命令默认做验证。

## 1. 看现状（只读）

1. `git rev-parse --show-toplevel`、`git status -sb`、`git diff --stat`、`git log --oneline -5`。
2. 既没有未提交的改动、也没有未推送的提交：说明没有可提交的内容，停止。
3. 记下：仓库名、当前分支、哪些文件改了、哪些是未跟踪的。

## 2. 基线分支

- 用 `gh pr list --state merged -L 5 --json baseRefName` 看这个仓库最近合并的 PR 实际合到哪个分支，以它为准。参考：`backend`、`front-web`、`front-admin` 是 `dev`；`prd`、`database`、`g7b-cli`、`agents`、`detailed-design-document`、`wireframe` 是 `main`。
- 看不出来或有出入：向使用者确认，不要猜。

## 3. 分支

- 当前就在基线分支（`main` / `dev`）上：先 `git switch -c <分支名>`，**不要直接提交到基线分支**。分支名用 `<类型>/<任务号或主题>`，小写英文加短横线，如 `feat/1600-org-sync-feed`；子任务用父任务号加 `sub序号`，如 `feat/1600-sub3-org-sync-feed`。
- 已经在功能分支上：继续用它。
- 当前分支或工作区属于别的会话（有不是你这次产生的未提交改动）：只处理这次的，其余列出来，不要动。

## 4. 选择要提交的文件

- 列出全部改动文件，**只暂存与这次说明相关的**，逐个 `git add <文件>`；不要用 `git add -A` 或 `git add .`。
- 无关的改动、未跟踪的文件：列在汇报里，不提交。`node_modules`、`dist`、构建产物不提交。
- 发现疑似密钥（`.env`、`*.pem`、凭据文件，或内容里有密码、API Key、token）：**停止**，说明是哪个文件，不要提交也不要打印内容。
- 改动是修 bug 的：检查改动处是否有 `// fix: #<编号> <链接>` 注释，没有就补上，再继续。

## 5. 本地验证（默认做；提示词写了「跳过验证」才不做）

按仓库类型，只验证这次改动涉及的部分，结果要真实：

- **后端**（有 `pom.xml`）：`JAVA_HOME` 用 temurin-11；`mvn -o -DskipTests compile`；`mvn -o checkstyle:check`（改动到的文件要整文件零违规，仓库里其他文件的既有违规要分清楚，不算你的）；`mvn -o test -Dtest='<改动涉及的测试类>*'`（带 `@Nested` 的类一定要用 `类名*`，否则可能一个都没跑）。这些命令常超过 2 分钟，放到后台运行并等结果，不要用 `sleep` 轮询。
- **前端**（`front-web`、`front-admin`）：**不要运行 `npm run lint`**——它带 `--fix`，会改全仓库的文件。改用 `npx eslint <改动的文件>`（不加 `--fix`）；相关用例单独跑 `npx vitest run <具体 spec>`，不要跑整个目录；再 `npm run build` 做类型检查。
- **命令行工具**（`g7b-cli`）：`npx tsc --noEmit`、`npx vitest run <相关用例>`。该仓库没有 eslint 配置，不要为此改格式。
- **文档类仓库**（`prd`、`database`、`detailed-design-document`、`wireframe`）：不跑测试；检查相对链接能解析、编号没有重复（PRD 的具体检查见 `/gjob-prd`）。
- **有失败时，必须和基线对照具体失败的用例和原因，不能只比较失败数量**：在目标分支的干净检出（临时 worktree，用完删掉）上跑同一批，比较失败的是哪些，区分「既有失败」和「自己引入的」。自己引入的必须修，既有的写进 PR 描述。
- 记录：跑了什么命令、真实结果、没跑到的部分。跳过验证时记为「未验证」。

## 6. 提交

- 提交信息：`<type>(<scope>): <subject> [agent: claude]`，空一行写正文（做了什么、为什么），最后一行署名：`Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`。`type` 取 `feat`、`fix`、`docs`、`style`、`refactor`、`perf`、`test`、`chore`、`ci`。
- 提交被 hook 拒绝：修复问题后**新建**提交，不用 `--amend`，不用 `--no-verify`。

## 7. 推送并开 PR

1. `git push -u origin <分支>`。被拒绝：先 `git fetch` 看远程有没有新提交，原样报告，**不要 force push**。
2. `gh pr create --base <基线> --head <分支> --title "<标题>" --body "<描述>"`。描述包含：概要；验证（跑了什么、结果）；**未验证和已知限制**；依赖（别的 PR、需要先部署的东西）；关联任务（`g7b #<号>`；子任务写 `g7b #1600 子任务 3`，不单独写 `1600-3`，GitHub 不会把它识别为任务引用）；最后一行 `🤖 Generated with [Claude Code](https://claude.com/claude-code)`。
3. 描述里不要出现没做过的验证，也不要把既有失败说成已通过。

## 8. 汇报（中文）

PR 链接、基线分支、提交号、验证结果（命令与结果）、没验证到的部分、没提交的改动、疑似问题。最后提示：合并用 `/gjob-pr-merge <PR 号>`。

## 规则

- 不合并 PR、不 force push、不删分支、不改 git 配置。
- 只提交这次要提交的文件。
- 命令失败时原样报告，不要换办法绕过。
- 汇报用中文；提交信息、PR 描述按仓库惯例。
