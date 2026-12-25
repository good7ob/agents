# agents

good7ob 的 Claude Code 斜杠命令和 skill。斜杠命令统一以 `gjob-` 开头；skill 见下文「[Skill](#skill)」。**命令后面直接写你想做的事就行**，不用记参数；缺了什么，命令会告诉你补什么。

需求依据：prd-0121「gjob 命令集」。

## 怎么用

```
/gjob-sync
/gjob-exc-task 1583
/gjob-exc-task 1583 先只做后端部分
/gjob-rpt 本周
/gjob-new-task good7ob 项目里建个任务：补 front-admin 登录 403 的验证账号，优先级高
/gjob-new-pkg good7ob 项目，front-admin 缺口补齐：1. 修登录 403（P0） 2. 平台配置补 5 页（P1）
/gjob-new-ask 问阿明：游标要不要带时间窗口？A 带 B 不带，关联任务 1600
/gjob-pr 关联 #1600，补组织级增量接口
/gjob-pr-merge 561 并部署
/gjob-deploy 前端 管理端
/gjob-prd 给 prd-0121 加一个创建问题的命令
/gjob-checkpoint 1600 接口已合并，下一步写命令行
/gjob-auto-work 3815
/gjob-auto-work --time 90m 周发布检查 env=test --merge
```

## 命令

| 命令 | 做什么 | 后面怎么写 |
|---|---|---|
| [`/gjob-sync`](commands/gjob-sync.md) | 拉取自上次以来与我相关的任务和动态（只读） | 什么都不用写 |
| [`/gjob-exc-task`](commands/gjob-exc-task.md) | 执行一个任务：开始、实施、收尾，并创建工作日志 | 任务号，后面可以接一句补充要求 |
| [`/gjob-rpt`](commands/gjob-rpt.md) | 看做了什么、花了多久（只读） | 不写 = 今天；也可写「本周」「10月12日」「任务 1583」 |
| [`/gjob-new-task`](commands/gjob-new-task.md) | 创建一个任务 | 在哪个项目、建什么；优先级、截止日期、父任务想到就写 |
| [`/gjob-new-pkg`](commands/gjob-new-pkg.md) | 创建任务包（父任务 + 子任务），先给方案，你确认后才创建 | 在哪个项目、叫什么、包含哪些子任务 |
| [`/gjob-new-ask`](commands/gjob-new-ask.md) | 创建一个问题交给某人回答，不替人回答 | 要问什么、选项、问谁、关联的任务 |
| [`/gjob-pr`](commands/gjob-pr.md) | 本地验证后提交、推送并开 PR（**不合并**） | 关联的任务和说明；不想验证就写「跳过验证」 |
| [`/gjob-pr-merge`](commands/gjob-pr-merge.md) | 把改动（或指定分支）提交、建 PR 并合并；写「部署」才部署 dev，并逐项核对部署真的生效。替代原来的 `/gjob-merge` | PR 号、分支或链接，缺省取当前分支；可加「并部署」 |
| [`/gjob-deploy`](commands/gjob-deploy.md) | 部署 dev 并逐项核对生效 | 部署哪个：后端、前端、管理端、帮助文档 |
| [`/gjob-prd`](commands/gjob-prd.md) | 新建或修改 PRD，同步编号、版本、索引、统计并自检（不提交） | 改哪份或新写什么，直接写要点 |
| [`/gjob-exc-pkg`](commands/gjob-exc-pkg.md) | 执行任务包：先列执行顺序与可并行项，确认后才动手，逐个按单任务流程执行 | 父任务号，可附补充要求；要验证加 `--verify` |
| [`/gjob-done`](commands/gjob-done.md) | 收尾：载入收尾技能 `done`，带任务号完成验证、提交、写工作记录 | 任务号，可附补充说明 |
| [`/gjob-recap`](commands/gjob-recap.md) | 回顾一段时间的成果（只读）：GitHub 代码行与 PR、平台上的任务和动态 | 「昨天」「上周」「上个月」或起止日期 |
| [`/gjob-auto-work`](commands/gjob-auto-work.md) | 限时自主循环：分解、执行、核对、留检查点，过程中不发问；执行细节取自模板或任务 | `--time` 时长（默认 2h）+ 模板名或任务号；可加 `key=值`、`--merge`、`--deploy`、`--no-verify` |
| [`/gjob-trace`](commands/gjob-trace.md) | 核对本机采集有没有漏记，只列出不补写（只读） | 不写 = 今天；也可写「昨天」或日期 |
| [`/gjob-workspace-clean`](commands/gjob-workspace-clean.md) | 清理已合并的本地 worktree 和远端分支 | 不写直接执行；写「演练」只列清单，也可指定仓库名 |
| [`/gjob-checkpoint`](commands/gjob-checkpoint.md) | 把当前进展存成任务上的一条检查点，换会话、换人、隔几天都能接着做 | 任务号和补充说明，没有任务就写「无任务」 |

计划中还没有的：`/gjob-log`（补写工作日志）。

## 几个默认行为

- **`/gjob-exc-task` 默认不做验证**。要验证，在后面加 `--verify`（只在文字里写「要验证」不算）。不验证时，汇报和工作日志都会写「未验证」。
- **`/gjob-exc-task`、`/gjob-done` 做完后任务是「待验收」，不是「已完成」**：开始用 `good7ob agent start`，完成用 `agent end --done`，卡住用 `agent end --blocked`（技能 `good7ob-task-sync`）；AI 不自己把任务置为已完成，由负责人验收。改动还没推送时不发完成。
- **执行中需要你确认的事**，会用命令行创建一个问题，而不是在对话里直接问。
- **创建任务和任务包前会先查重**；任务包会先给方案，等你回复「确认创建」才创建。
- **时间不用你填**：开始和结束时间由采集 hook 记录，命令不估算耗时。
- 项目可以写项目号，也可以写项目名；写项目名时如果有几个相近的，命令会让你选，不会猜。
- **`/gjob-pr` 默认做本地验证**（本组织没有 CI）；前端不会运行带自动修复的 `npm run lint`，只检查改动的文件。
- **`/gjob-checkpoint` 只保存进展，不是收尾**：写成任务上的一条 500 字内的动态（状态、完成、下一步、待决问题、现场），不改任务状态；内容只取可核实的（git、PR、未回答的问题、对话里真实做过的事），没验证的写「未验证」，没有新进展不重复写。
- **`/gjob-pr-merge` 和 `/gjob-deploy` 只做你明说的事**：不写「部署」就不部署；`/gjob-deploy` 不写部署哪个就不执行，绝不会无参数把三个环境一起部署。部署的是各仓库 **dev 分支**的最新提交。
- **部署的核对不信脚本退出码**：逐项看流水线版本、ECS 滚动、运行中的镜像是否包含要部署的提交；前端和管理端只能确认到「流水线成功、地址能访问」，页面是否真的更新会如实写明未验证。

## 前置条件

1. 已安装并登录 `good7ob` 命令行，版本需包含 `good7ob sync`。用 `good7ob whoami` 确认登录状态。`/gjob-exc-task`、`/gjob-done` 用 `agent start / end` 上报开始和结束，需要 **0.6.0** 及以上：`npm i -g https://github.com/good7ob/g7b-cli/releases/latest/download/good7ob-cli.tgz`（GitHub Release 的安装包）。
2. `/gjob-pr`、`/gjob-pr-merge` 需要 `git` 和已登录的 `gh`；`/gjob-pr-merge`、`/gjob-deploy` 的部署还需要有权限的 `aws` 命令行和 `tools/deploy` 里的部署脚本。
3. 人类用户同步要指定组织：`good7ob config set org-id <组织号>`（设置一次即可）。AI 员工用自己所属的组织，不需要设置。
4. `/gjob-rpt` 的耗时来自本机采集（`.claude/trace/`）。没有挂采集 hook 时，报告只含平台工作日志，并会如实写明。

## 安装

把 `commands/` 下的文件复制到项目的 `.claude/commands/`（只在该项目用），或 `~/.claude/commands/`（所有项目用）。之后在 Claude Code 里输入 `/gjob-` 即可补全。

## Skill

`skills/` 下是 good7ob 发布的 Claude Code skill 副本，原件在 [g7b-cli](https://github.com/good7ob/g7b-cli) 的 `assets/skills/`。**不要在这里直接改**：先改 g7b-cli，合并后再用 `scripts/sync-skills.sh` 同步过来。

| Skill | 做什么 | 规则版本 | 同步自 |
|---|---|---|---|
| [`good7ob-task-sync`](skills/good7ob-task-sync/SKILL.md) | 在平台任务上工作时同步任务状态：开工 `good7ob agent start`，完成 `agent end --done`，卡住 `agent end --blocked`（prd-0192「任务状态同步四层」第 1 层） | 1 | g7b-cli `12f977d` |

**安装**，二选一：

- **推荐**：`good7ob agent hooks install`（需要 CLI 0.6.0 及以上）。它把 skill 装到 `~/.claude/skills/good7ob-task-sync/`，同时装好会话 hook 和 git 推送 hook；CLI 或 skill 版本落后时，hook 会提示升级。
- **手动**：把 `skills/good7ob-task-sync/` 整个目录复制到 `~/.claude/skills/`（所有项目用）或项目的 `.claude/skills/`。这样只有 skill，没有 hook；skill 里的 `agent start / end` 仍要 CLI 0.6.0 及以上。以后再运行 `agent hooks install` 会覆盖这个目录。

**同步**（维护者）：

```
scripts/sync-skills.sh ../g7b-cli            # 从 g7b-cli 的 origin/main 同步
scripts/sync-skills.sh --check ../g7b-cli    # 只比对，不一致时退出码 1
```

同步后更新上表的「同步自」，提 PR。

## 已知限制

- 命令行没有「任务依赖」命令，`/gjob-new-pkg` 只把「依赖：#任务号」写进子任务描述，**不会在平台上建立依赖关系**。
- 平台工作日志经 MCP 写入的近期记录常没有开始时间和耗时，报告里显示「—」，不是 0。
- 还没有在真实场景下完整跑过：`/gjob-exc-task`、`/gjob-new-task`、`/gjob-new-pkg`、`/gjob-new-ask`、`/gjob-pr`、`/gjob-pr-merge`、`/gjob-deploy`、`/gjob-prd`、`/gjob-checkpoint`（读取和排版在真实数据上跑过，写入没有）；`/gjob-sync` 只有人类身份路径在 dev 实测过。`/gjob-pr-merge`、`/gjob-deploy` 里「是否包含某个提交」的判断在真实仓库上验证过，部署流程本身没有被触发过。
- `/gjob-pr-merge` 与 `/gjob-deploy` 里有一段重复的部署核对规则，修改时两处都要改。

## 新增一个命令

1. 先在 prd-0121 的命令清单里登记命令名、用途、是否写平台。
2. 在 `commands/` 下新建 `gjob-<名称>.md`：开头写 frontmatter（`description`、`argument-hint`、`allowed-tools`），正文依次写用途、步骤、规则。**参数按提示词来设计**：从一段话里提取信息，缺必填项才停下来问，选项只做可选简写。
3. 命令里用到的命令行子命令，先用 `--help` 核对确实存在。
4. 命名一律 `gjob-` 开头、全小写；写平台的步骤必须回读；失败如实报告。
5. 提 PR，说明依赖，以及验证到了什么程度、没验证到什么。
