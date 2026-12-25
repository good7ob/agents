---
description: 执行单个 g7b 任务：开始、实施、收尾，并用命令行创建工作日志。后面直接写任务号，可附一句补充要求，如 /gjob-exc-task 1583 先只做后端部分；要验证时加 --verify
argument-hint: "<任务号> [补充要求] [--verify]"
allowed-tools: Bash(good7ob pm task get:*), Bash(good7ob pm task list:*), Bash(good7ob pm task update:*), Bash(good7ob pm task requirement-check:*), Bash(good7ob pm task requirement-ack:*), Bash(good7ob pm project get:*), Bash(good7ob cache pull:*), Bash(good7ob pm activity post:*), Bash(good7ob question create:*), Bash(good7ob log save:*), Bash(good7ob log get:*), Bash(good7ob whoami:*), Bash(good7ob --version), Bash(good7ob agent start:*), Bash(good7ob agent end:*)
---

# gjob-exc-task

用途：把一个 g7b 任务从开始做到收尾，并留下工作日志。
参数：`$ARGUMENTS` 是一段提示词，例如 `1583`、`任务 #1583`、`1583 先只做后端部分`。
- 里面的**任务号**（纯数字，`#` 可有可无；子任务写「父任务号-序号」，如 `1600-3`）是要执行的任务；其余文字是本次的**补充要求**，照着做，并在工作日志的备注里写明。
- **默认不做验证**。只有提示词里带了 `--verify`，才执行第 4 步的验证；单靠文字里写「要验证」不算，需要验证请明确加 `--verify`。
写平台：是（开始、结束信号与任务状态、动态备注、问题、工作日志）。依赖：`good7ob agent start / end`（命令行 **0.6.0** 及以上）、`good7ob pm task`、`good7ob pm activity`、`good7ob question`、`good7ob log`；技能 `good7ob-task-sync`（规则 v1）、`good7ob-platform-operations`、`agent-work-logging`（prd-0121 FP-3）。
时间：开始与结束时间由采集 hook 记录（`trace.sh`），平台上的执行时长由 `agent start / end` 记录；本命令与你都不要手填时间、不要估算耗时。

## 0. 检查参数

1. 从 `$ARGUMENTS` 里取出 `--verify`（有则记为「要验证」）。
2. 在剩下的文字里找任务号：第一个出现的任务号：纯数字（`#1583`、`任务 1583`、`1583` 都认），或子任务的「父任务号-序号」（`#1600-3`、`1600-3`）。没有任务号：说明用法（后面直接写任务号），停止，不要猜。
2.1 **子任务写法**：子任务写成「父任务号-序号」（`1600-3`、`#1600-3`）时：命令行只有 `pm task get / update / delete` 认这个写法，要带范围（`--project <项目号>` 或 `--org <组织号>`，提示词里有就带上，没有就用命令行当前的项目 / 组织，都没有就停止，请使用者补项目号）；`dep`、`activity`、`question`、`log`、`requirement-*` 等其余子命令只认内部编号。所以先运行 `good7ob pm task get 1600-3 --project <项目号> --json`，取回读里的 `id`（内部编号）和 `displayNo`，之后所有命令里的 `<任务号>` 一律用这个 `id`，对使用者的汇报里写展示号。命令行不认识这个写法（版本太旧）或查不到：原样报告，停止，不要自己猜内部编号。纯数字照旧，不经过转换。
3. 文字里出现**多个**不同的任务号，且看不出哪个是要执行的：列出来请使用者指明；要批量执行说明请用 `/gjob-exc-pkg`，停止。
4. 任务号以外的文字是补充要求。补充要求和任务描述冲突、或会明显扩大任务范围时，按第 3 步的方式创建问题确认，不要自行取舍。
5. 以 `--` 开头但不认识的选项：原样告诉使用者，停止，不要忽略。
6. **命令行版本**：运行 `good7ob --version`。低于 `0.6.0`（没有 `agent start / end`）：告诉使用者从 GitHub Release 装新版——`npm i -g https://github.com/good7ob/g7b-cli/releases/latest/download/good7ob-cli.tgz`（校验文件 `good7ob-cli.tgz.sha256` 在同一个 Release 里），然后停止；不要退回用 `pm task update --status` 改状态。

## 1. 取任务（先读，不改）

1. 运行 `good7ob pm task get <任务号> --json`。取不到、已删除、或报无权访问：如实报告，停止。
2. 只看这些字段：`name`、`status`、`description`、`projectId`、`parentTaskId`、`executorType`。
3. `description` 以回读结果为准；如果看起来被截断（句子在中间结束），按第 3 步的方式创建问题确认缺失的部分，不要补全。
4. 状态已是 `completed`、`cancelled` 或 `awaiting_completion_approval`（待验收）：创建问题询问是否真的要重新执行（见第 3 步的创建方式），不要直接动手。
5. 找子任务：运行 `good7ob pm task list <projectId> --json`，筛出 `parentTaskId` 等于本任务的。再运行 `good7ob pm task dep list <任务号> --json` 看依赖：`blockingCount` 大于 0 说明还有前置任务没完成，如实报告并按第 3 步创建问题确认是否仍要开始，不要自行开始；命令不存在或调用失败时，如实说明「依赖未核对」，不要假设没有依赖。

6. **核对需求有没有变化**（任务建好之后，PRD 可能已经改了）：
   1. 先刷新本地缓存：`good7ob pm project get <projectId> --json` 取 `productId`（为空就跳过这一小步），再运行 `good7ob cache pull --product <productId> --only prd,tasks`（增量，很快）。缓存可能是旧的，所以开工前必须先拉，之后读 PRD 以缓存里的为准。
   2. 运行 `good7ob pm task requirement-check <任务号> --json`，看退出码：`0` 需求一致，继续第 2 步；`3` 需求已变更；`4` 需求已被移除；`5` 任务没有需求来源行，无法判断；其他（含 `1`）是命令出错，原样报告，停止。
   3. 退出码不是 `0`：**停下，不要进入第 2 步，不要改状态**。汇报：各来源 PRD 的记录版本 → 当前版本、`changedNote` / `removedNote` 里的需求编号。等使用者决定：
      - 「按新版继续」：运行 `good7ob pm task requirement-ack <任务号> --rebase`（任务没有来源行时去掉 `--rebase`），再继续；
      - 「改任务」或没有明确回复：停止，任务保持原样，由使用者先改任务或 PRD。
      退出码 `5` 时，使用者也可以给出 PRD 编号，用 `good7ob pm task update <任务号> --prd <PRD 编号>` 补上来源后重新核对；明确说「不核对，直接做」才继续，并在工作日志备注里写「无需求来源，未核对」。
   4. 不要自己决定「变化不大，继续做」。

## 2. 开始

照技能 `good7ob-task-sync` 第 1 条，用开工信号开始，不再用 `pm task update --status in_progress`：

1. `agent start` 只接受 `not_started`、`pending_agent`、`in_progress` 的任务（`not_started` 会自动转为 `in_progress`）。任务是 `blocked` 等其他状态（例如回答问题后接着做）：先运行 `good7ob pm task update <任务号> --status in_progress`，回读确认后再做下一步；状态机拒绝时原样报告，停止。
2. 运行 `good7ob agent start <任务号> --estimate <小时>`。`<小时>` 是你对这项工作的预计工作量，只在任务的预估为空时填进去；它不是耗时，不要拿它当工作日志的 `--duration`。看退出码：
   - `0`：继续。输出里写「执行占用未启用」时也继续，在汇报里写明平台没有记执行时长。
   - `3`：别的会话正在执行这个任务。把占用者和开始时间告诉使用者，停止；不要加 `--force` 接管。
   - 其他（含报「缺少会话 ID」、席位无权）：原样报告，停止；不要自己编 `--session`。
3. 写入没有报错不等于已落库：再运行 `good7ob pm task get <任务号> --json`，确认 `status` 确实是 `in_progress`。没变就停止并报告，不要继续后面的步骤。
4. 开始时间由 hook 记录，这里不用写任何时间。

## 3. 实施

- 按 `description` 和关联的 PRD 规则点执行；做什么、不做什么以任务描述为准，不要扩大范围。
- 开发类任务遵循仓库约定（`CLAUDE.md`）：先写测试再写实现；修 bug 要在改动处加 `// fix: #<编号> <链接>` 注释。
- 涉及支付、权限、多租户核心、外部契约时，改走严格流程（`docs/development-workflow-strict.md`），先创建问题确认。
- **中间有需要确认的内容，用命令行创建问题，不要在对话里直接问**：
  1. 能选择的用选择题：`good7ob question create --title "<问题，200 字内>" --type choice --source ai --task <任务号> --project <projectId> --description "<背景，含已知事实和你的推荐>" --option "a=<选项一>|<说明>" --option "b=<选项二>|<说明>" --json`（至少 2 个选项）；开放式的用 `--type text`。
  2. 默认负责人是任务的负责人；需要别人回答时才加 `--assignee <用户号>`。
  3. 记下返回的问题编号，在汇报里写出来。
  4. 然后判断：后面的工作依赖这个答案的，运行 `good7ob agent end <任务号> --blocked "等待问题 #<问题编号>：<一句话>"`（任务转为 `blocked`，原因写进状态变更记录，不再另发动态），用 `good7ob pm task get <任务号> --json` 回读确认是 `blocked`，停止实施，进入第 5 步的「未完成」分支；不依赖答案的部分可以先做完。退出码 `3`（别的会话在执行）或其他报错：原样报告，停止。
  5. 不要替使用者回答问题，也不要因为没有回复就按自己的推荐继续。
- 动手前发现信息不足、前置条件不成立：同样创建问题，不要硬做。

## 4. 验证（只有带了 `--verify` 才做）

- **没有 `--verify`：跳过本步，不运行任何测试或检查**，汇报里写「未验证（未指定 --verify）」。任务描述或验收条件里要求了验证时，也要在汇报和工作日志的备注里写明「任务要求验证，本次未验证」，但不因此阻止收尾。
- 有 `--verify`：运行和改动对应的本地检查与测试，并给出真实结果（后端：`mvn test -Dtest=...`、`mvn checkstyle:check`；前端：`npm run lint`、`npm run test`、`npm run build`）。
  - 测试类含 `@Nested` 时用 `类名*` 通配，否则可能一个都没跑；不要只比较失败数量，要核对具体失败的类和原因，区分既有失败和自己引入的失败。
  - 有失败或没跑到的部分，如实写出来，不得宣称完成。
  - 任务验收里含「真实环境验证」时，没有 dev 实测证据就不算完成。

## 5. 收尾状态

照技能 `good7ob-task-sync` 第 2～4 条，用结束信号收尾，不再用 `pm task update --status completed / blocked`：

- **做完了**：交付物已经提交（代码已推送或已发起代码评审，文档已提交评审），自检通过，带 `--verify` 时验证也通过。
  1. 第 1 步找到的子任务里有未完成的，不得发完成。
  2. 运行 `good7ob agent end <任务号> --done --summary "<交付了什么>"`。任务转为 `awaiting_completion_approval`（待验收），由负责人验收；AI 不自己把任务置为 `completed`，不要再运行 `pm task update --status completed`。
  3. 用 `good7ob pm task get <任务号> --json` 回读，确认 `status` 是 `awaiting_completion_approval`。退出码 `3` 或其他报错：原样报告，停止。
- **未完成**（只做了一部分，或改动还没推送）：运行不带结果的 `good7ob agent end <任务号>`，释放执行占用，状态保持 `in_progress`；再用 `good7ob pm activity post --task <任务号> --type NOTE --summary "<已完成什么、卡在哪、下一步>"` 记录（500 字内）。不得为了结束而改状态。
- **在等待问题的回答**：第 3 步已经用 `agent end --blocked` 结束并转为 `blocked`，这里不再发结束信号，也不再发动态。

## 6. 工作日志（用命令行创建）

用 `good7ob log save` 创建一条工作日志，不要写 `.claude/last-task.json`（结束 hook 看到这个文件会再写一条，造成重复）：

```
good7ob log save --summary "<做了什么，500 字内>" --agent claude-code --output "<提交号、产出路径或项目目录>" --project-id <projectId> --task-id <任务号> --task-type <feature|bugfix|refactor|docs|analysis|other> --status <success|failed|pending> --result <completed|partial|failed> --model <当前模型号> --remark "<验证情况、遗留事项>" --json
```

- 做完：`--status success --result completed`；未完成或在等待回答：`--status pending --result partial`；失败：`--status failed --result failed`，并加 `--error "<原因>"`。
- `--remark` 里必须写需求核对结果（一致 / 使用者决定按新版继续 / 无需求来源未核对）和验证情况：带了 `--verify` 写验证的命令与结果；没带写「未验证（未指定 --verify）」；有创建过问题的写上问题编号。
- 耗时：在 `.claude/trace/` 里找最近修改、且 `refs` 含本任务号的 `*.summary.json`，用它的 `duration_s × 1000` 作为 `--duration`；找不到就不传，不要估算。
- 创建后用返回的记录号运行 `good7ob log get <记录号> --json` 回读，确认任务号、状态、结果与上面一致。创建失败：原样报告错误，不要重试写第二条。

## 7. 汇报（中文）

输出这些，缺的写「无」：任务号（子任务写展示号）与名称、最终状态（回读到的；做完时是「待验收」）、做了什么（3 句内）、验证情况（做了什么、或「未验证」）、创建的问题编号、工作日志记录号、遗留事项。起止时间写「由采集记录，见 `/gjob-rpt`」，不要自己写。

## 规则

- 不得为了完成命令而改动任务描述、优先级、负责人。唯一例外：使用者明确决定「按新版继续」或补需求来源后，由 `requirement-ack --rebase` / `update --prd` 更新描述里的「需求来源」行。
- 需要确认的事一律创建问题，不在对话里发问，也不自行决定。
- 回读失败、状态不符、命令报错：原样报告错误，不要换别的办法绕过；认证失效（含「未登录或凭证已失效」）时停止，不要重试。
- 只汇报真实发生的结果，不编造测试通过、提交号或链接。
- 在 commit、PR、问题、动态里引用子任务时写「#1600 子任务 3」，不单独写 `1600-3`（GitHub 不会把它识别为任务引用）；汇报与工作日志备注里的任务号写展示号。
- 汇报用中文；代码、提交信息、PR 按仓库惯例。
