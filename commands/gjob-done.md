---
description: 收尾：载入现有收尾技能 done，带上任务号完成验证、提交、写工作记录（P2）。后面直接写任务号，如 /gjob-done 1883、/gjob-done 1883 只提交后端
argument-hint: "<任务号> [补充说明]"
allowed-tools: Skill, Read, Bash(good7ob pm task get:*), Bash(good7ob pm task update:*), Bash(good7ob log save:*), Bash(good7ob log get:*), Bash(good7ob whoami:*), Bash(good7ob --version), Bash(good7ob agent start:*), Bash(good7ob agent end:*), Bash(git status:*), Bash(git branch:*), Bash(git log:*), Bash(git diff:*), Glob
---

# gjob-done

用途：一件事做完了（代码已写好、还没提交），用一条命令收尾：验证、提交、写工作记录。**这个命令只是入口**：具体怎么验证、怎么提交，全部由现有技能 `done`（`tools/skills/coding-tools/done/SKILL.md`）决定，**不在这里重复实现**。
参数：`$ARGUMENTS` 是一段提示词：**任务号**（纯数字，`#` 可有可无，如 `1883`、`#1883`、`任务 1883`；子任务写「父任务号-序号」，如 `1600-3`）和可选的补充说明（如「只提交后端」）。
写平台：是（本命令用 `agent start / end` 上报开始和结束，任务状态随之变化；技能写工作记录）。依赖：技能 `done`、`good7ob-task-sync`（规则 v1）、`agent-work-logging`、`good7ob-platform-operations`；`good7ob agent start / end`（命令行 **0.6.0** 及以上）、`good7ob pm task`、`good7ob log`（prd-0121 FP-3，`rp-gjob-exec-0026`）。
**与 `/gjob-exc-task` 的区别**：`/gjob-exc-task` 是从头做一个任务；本命令用于**活已经做完**、只补收尾的场景（比如自己手工改完了代码）。

时间：开始与结束时间由采集 hook 记录（`trace.sh`），本命令与你都不要手填时间、不要估算耗时。

## 0. 检查参数

1. 在 `$ARGUMENTS` 里找任务号：第一个出现的任务号（纯数字，或子任务的「父任务号-序号」）。没有：说明用法（后面直接写任务号），停止，不要猜；也不要从分支名推断后直接动手——可以把分支名里的编号作为候选**告诉使用者并停止**。
   子任务写成「父任务号-序号」（`1600-3`、`#1600-3`）时：命令行只有 `pm task get / update / delete` 认这个写法，要带范围（`--project <项目号>` 或 `--org <组织号>`，提示词里有就带上，没有就用命令行当前的项目 / 组织，都没有就停止，请使用者补项目号）；`dep`、`activity`、`question`、`log`、`requirement-*` 等其余子命令只认内部编号。所以先运行 `good7ob pm task get 1600-3 --project <项目号> --json`，取回读里的 `id`（内部编号）和 `displayNo`，之后所有命令里的 `<任务号>` 一律用这个 `id`，对使用者的汇报里写展示号。命令行不认识这个写法（版本太旧）或查不到：原样报告，停止，不要自己猜内部编号。纯数字照旧，不经过转换。
2. 出现多个不同的任务号：列出来请使用者指明，停止。
3. 任务号以外的文字是补充说明，原样交给技能。以 `--` 开头的选项：原样告诉使用者说明本命令不接受选项，停止。
4. **命令行版本**：运行 `good7ob --version`。低于 `0.6.0`（没有 `agent start / end`）：告诉使用者从 GitHub Release 装新版——`npm i -g https://github.com/good7ob/g7b-cli/releases/latest/download/good7ob-cli.tgz`（校验文件 `good7ob-cli.tgz.sha256` 在同一个 Release 里），然后停止；不要退回用 `pm task update --status` 改状态。

## 1. 确认任务和现场（只读）

- `good7ob pm task get <任务号> --json`：取不到或已删除：停止。把任务名和当前状态告诉使用者；状态已是 `completed` 或 `awaiting_completion_approval`（待验收）：说明已经完成过或已交验收，问是否仍要收尾（只补提交、不再改状态，也不发开始、结束信号），**等回答**。
- 当前目录是 git 仓库时：`git branch --show-current`、`git status --short`。**没有任何未提交改动，也没有未推送的提交**：说明没有可收尾的内容，停止，不要创建空提交或空工作记录。
- 工作区里有明显不属于这个任务的改动（别的任务的文件、别的会话产生的未提交文件）：列出来，请使用者确认哪些要提交，**不要全部 `git add`**。

## 1.1 开始信号

确认有可收尾的内容后，照技能 `good7ob-task-sync` 第 1 条发开始信号（`agent end --done` 只接受进行中的任务，所以收尾也要先开始）：

1. `agent start` 只接受 `not_started`、`pending_agent`、`in_progress` 的任务。任务是 `blocked` 等其他状态：先运行 `good7ob pm task update <任务号> --status in_progress`，回读确认后再做下一步；状态机拒绝时原样报告，停止。
2. 运行 `good7ob agent start <任务号> --estimate <小时>`（`<小时>` 是剩下的收尾工作的预计工作量，只在任务的预估为空时填进去，不是耗时）。退出码 `0` 继续（输出写「执行占用未启用」时也继续，汇报里写明）；`3` 是别的会话正在执行：把占用者告诉使用者，停止，不要加 `--force`；其他（含「缺少会话 ID」）：原样报告，停止。
3. `good7ob pm task get <任务号> --json` 回读，确认是 `in_progress`。

## 2. 载入收尾技能并执行

- 用 Skill 工具载入 `done`。如果技能没有安装（调用失败或列表里没有）：用 Read 读取 `tools/skills/coding-tools/done/SKILL.md`（从工作区根目录起算），**按其中的步骤顺序执行**；不要凭记忆自己编一套流程。
- 把第 1 步确认的任务号（子任务给 `id` 和展示号）和补充说明交给它，让它按自己的步骤做：本地验证 → 测试 → 提交 → 更新任务 → 写工作记录。**每一步以技能为准**，技能里「验证没过就停止」的地方就停止，不得绕过。唯一例外是「更新任务」：按第 3 步用 `agent end` 上报，**不运行技能里的 `pm task update --status completed`**。
- 技能要求「问使用者」的地方（如没有对应任务是否新建）照做，等回答。

## 3. 本命令额外约束

- **工作日志只写一条，用命令行写**：用 `good7ob log save`（`agent-work-logging`），**不要写 `.claude/last-task.json`**——结束 hook 看到这个文件会再写一条，造成重复。
- **耗时取自采集**：在 `.claude/trace/` 里找最近修改、且 `refs.tasks` 含本任务号的 `*.summary.json`，用它的 `duration_s × 1000` 作为 `--duration`；找不到就不传，**不要估算**。
- 写完后用返回的记录号 `good7ob log get <记录号> --json` 回读，确认任务号、状态、结果与实际一致；任务状态用 `good7ob pm task get <任务号> --json` 回读。
- **结束信号代替「更新任务为完成」**（技能 `good7ob-task-sync` 第 2～4 条）：
  - 提交已推送或已开 PR，且验证通过：运行 `good7ob agent end <任务号> --done --summary "<交付了什么>"`。任务转为 `awaiting_completion_approval`（待验收），由负责人验收；AI 不自己置为 `completed`。回读确认是 `awaiting_completion_approval`。
  - 只在本地提交、没有推送：运行不带结果的 `good7ob agent end <任务号>`，状态保持 `in_progress`；汇报里提示推送或开 PR 后再运行 `good7ob agent end <任务号> --done --summary "<交付了什么>"`。
  - 卡在要别人答复或补条件的地方：运行 `good7ob agent end <任务号> --blocked "<缺什么、在等谁>"`，回读确认是 `blocked`。
  - 退出码 `3`（别的会话在执行）或其他报错：原样报告，停止，不要加 `--force`。
- 验证不通过、不能提交时：**不得发完成**，运行不带结果的 `good7ob agent end <任务号>`（或卡住时用 `--blocked`），工作日志写 `--status pending --result partial`，`--remark` 写清卡在哪一步。

## 4. 汇报（中文）

输出这些，缺的写「无」：任务号与名称、最终状态（回读到的；发了完成时是「待验收」）、验证做了什么（命令与结果，或「未验证」及原因）、提交了哪些仓库和提交号、工作日志记录号、耗时是否取自采集（取到了写分钟数，没取到写「无采集数据，未填耗时」）、需要使用者接着做的事。

## 规则

- 不替技能做决定：技能说要问就问，说要停就停。
- 不为了完成命令而改动任务描述、优先级、负责人。
- 命令报错、回读失败、认证失效（含「未登录或凭证已失效」）：原样报告错误并停止，不要换别的办法绕过，不要重试写第二条记录。
- 只汇报真实发生的结果，不编造测试通过、提交号或链接。
- 汇报用中文；代码、提交信息、PR 按仓库惯例。
