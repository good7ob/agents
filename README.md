# agents

good7ob 的 Claude Code 斜杠命令。统一以 `gjob-` 开头，用来在 Claude Code 里处理 g7b 的任务、任务包和报告。

需求依据：prd-0121「gjob 命令集」（命令清单、每条规则和验收场景都在那份 PRD 里）。

## 命令清单

| 命令 | 用途 | 写平台 |
|---|---|:--:|
| [`/gjob-sync`](commands/gjob-sync.md) | 增量拉取平台上与我相关的任务与动态（只读） | 否 |
| [`/gjob-exc-task <任务号> [--verify]`](commands/gjob-exc-task.md) | 执行单个任务：开始、实施、收尾，并用命令行创建工作日志 | 是 |
| [`/gjob-rpt [today\|week\|<日期>\|task <任务号>] [--file]`](commands/gjob-rpt.md) | 执行报告：每个任务的开始、结束、耗时、概要、结果（只读） | 否 |
| [`/gjob-new-task <项目号> <标题> [...]`](commands/gjob-new-task.md) | 创建一个任务，创建前查重、创建后回读 | 是 |
| [`/gjob-new-pkg <项目号> <标题> [--tag] [--from]`](commands/gjob-new-pkg.md) | 创建任务包（父任务 + 子任务），先给方案、确认后才创建 | 是 |

计划中但还没有的：`/gjob-exc-pkg`（执行任务包）、`/gjob-prd`（编辑 PRD）、`/gjob-trace`（核对采集有没有漏记）、`/gjob-done`（收尾提交）。

## 前置条件

1. 已安装并登录 `good7ob` 命令行工具，版本需包含 `good7ob sync`（g7b-cli 的 `sync` 命令）。用 `good7ob whoami` 确认登录状态。
2. 人类用户同步需要指定组织：`good7ob config set org-id <组织号>`，或环境变量 `GOOD7OB_ORG_ID`，或在命令后加 `--org-id`。AI 员工使用自己所属的组织，不需要设置。
3. `/gjob-rpt` 的耗时数据来自本机采集（`.claude/trace/`，由采集 hook 写入）。没有挂采集 hook 时，报告只含平台工作日志，并会如实写明。

## 安装

把 `commands/` 下的文件复制到：

- 某个项目里使用：`<项目>/.claude/commands/`
- 所有项目里使用：`~/.claude/commands/`

然后在 Claude Code 里输入 `/gjob-` 即可补全。

## 约定

- **命名**：一律 `gjob-` 开头、全小写，结构 `gjob-<动作>[-<对象>]`；参数里的任务号是纯数字（`#1583` 写成 `1583`）。
- **先登记再写**：新增命令要先在 prd-0121 的命令清单里登记，再写命令文件。
- **命令只做编排**：具体领域规则写在技能里（如 `good7ob-platform-operations`），命令里按名称引用，不复制。
- **起止时间由 hook 采集**：命令和模型都不手填时间、不估算耗时。
- **写平台的命令都要回读**：写入没有报错不等于已落库，状态和内容要读回来核对。
- **失败如实报告**：命令报错原样报告，不改用别的办法拼出结果；认证失效时停止，不重试。
- **汇报用中文**。

## 已知限制

- `/gjob-exc-task` 默认**不做验证**，只有带 `--verify` 才会运行测试和检查；不带时汇报和工作日志都会写「未验证」。
- 命令行没有「任务依赖」命令，`/gjob-new-pkg` 只把「依赖：#任务号」写进子任务描述，**不会在平台上建立依赖关系**。
- 平台工作日志的日期过滤按 UTC 日且不含结束日；经 MCP 写入的近期日志常没有开始时间和耗时，报告里显示「—」，不是 0。
- `/gjob-sync` 的 AI 员工身份、被提及这两条路径，以及 `/gjob-exc-task`、`/gjob-new-task`、`/gjob-new-pkg` 三个命令，还没有在真实任务上完整跑过；`/gjob-sync` 的人类身份路径已在 dev 实测。

## 新增一个命令

1. 在 prd-0121 的命令清单里登记命令名、用途、参数、是否写平台、优先级。
2. 在 `commands/` 下新建 `gjob-<名称>.md`，开头写 frontmatter（`description`、`argument-hint`、`allowed-tools`），正文依次写：用途与参数、步骤、规则。
3. 命令里用到的命令行子命令，先用 `--help` 核对确实存在。
4. 提 PR，说明依赖和验证到了什么程度、没验证到什么。
