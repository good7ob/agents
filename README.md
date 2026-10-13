# agents

good7ob 的 Claude Code 斜杠命令，统一以 `gjob-` 开头。**命令后面直接写你想做的事就行**，不用记参数；缺了什么，命令会告诉你补什么。

需求依据：prd-0121「gjob 命令集」。

## 怎么用

```
/gjob-sync
/gjob-exc-task 1583
/gjob-exc-task 1583 先只做后端部分
/gjob-rpt 本周
/gjob-new-task good7ob 项目里建个任务：补 front-admin 登录 403 的验证账号，优先级高
/gjob-new-pkg good7ob 项目，front-admin 缺口补齐：1. 修登录 403（P0） 2. 平台配置补 5 页（P1）
```

## 命令

| 命令 | 做什么 | 后面怎么写 |
|---|---|---|
| [`/gjob-sync`](commands/gjob-sync.md) | 拉取自上次以来与我相关的任务和动态（只读） | 什么都不用写 |
| [`/gjob-exc-task`](commands/gjob-exc-task.md) | 执行一个任务：开始、实施、收尾，并创建工作日志 | 任务号，后面可以接一句补充要求 |
| [`/gjob-rpt`](commands/gjob-rpt.md) | 看做了什么、花了多久（只读） | 不写 = 今天；也可写「本周」「10月12日」「任务 1583」 |
| [`/gjob-new-task`](commands/gjob-new-task.md) | 创建一个任务 | 在哪个项目、建什么；优先级、截止日期、父任务想到就写 |
| [`/gjob-new-pkg`](commands/gjob-new-pkg.md) | 创建任务包（父任务 + 子任务），先给方案，你确认后才创建 | 在哪个项目、叫什么、包含哪些子任务 |

计划中还没有的：`/gjob-exc-pkg`（执行任务包）、`/gjob-prd`（编辑 PRD）、`/gjob-trace`（核对采集有没有漏记）、`/gjob-done`（收尾提交）。

## 几个默认行为

- **`/gjob-exc-task` 默认不做验证**。要验证，在后面加 `--verify`（只在文字里写「要验证」不算）。不验证时，汇报和工作日志都会写「未验证」。
- **执行中需要你确认的事**，会用命令行创建一个问题，而不是在对话里直接问。
- **创建任务和任务包前会先查重**；任务包会先给方案，等你回复「确认创建」才创建。
- **时间不用你填**：开始和结束时间由采集 hook 记录，命令不估算耗时。
- 项目可以写项目号，也可以写项目名；写项目名时如果有几个相近的，命令会让你选，不会猜。

## 前置条件

1. 已安装并登录 `good7ob` 命令行，版本需包含 `good7ob sync`。用 `good7ob whoami` 确认登录状态。
2. 人类用户同步要指定组织：`good7ob config set org-id <组织号>`（设置一次即可）。AI 员工用自己所属的组织，不需要设置。
3. `/gjob-rpt` 的耗时来自本机采集（`.claude/trace/`）。没有挂采集 hook 时，报告只含平台工作日志，并会如实写明。

## 安装

把 `commands/` 下的文件复制到项目的 `.claude/commands/`（只在该项目用），或 `~/.claude/commands/`（所有项目用）。之后在 Claude Code 里输入 `/gjob-` 即可补全。

## 已知限制

- 命令行没有「任务依赖」命令，`/gjob-new-pkg` 只把「依赖：#任务号」写进子任务描述，**不会在平台上建立依赖关系**。
- 平台工作日志经 MCP 写入的近期记录常没有开始时间和耗时，报告里显示「—」，不是 0。
- 还没有在真实任务上完整跑过：`/gjob-exc-task`、`/gjob-new-task`、`/gjob-new-pkg`；`/gjob-sync` 只有人类身份路径在 dev 实测过。

## 新增一个命令

1. 先在 prd-0121 的命令清单里登记命令名、用途、是否写平台。
2. 在 `commands/` 下新建 `gjob-<名称>.md`：开头写 frontmatter（`description`、`argument-hint`、`allowed-tools`），正文依次写用途、步骤、规则。**参数按提示词来设计**：从一段话里提取信息，缺必填项才停下来问，选项只做可选简写。
3. 命令里用到的命令行子命令，先用 `--help` 核对确实存在。
4. 命名一律 `gjob-` 开头、全小写；写平台的步骤必须回读；失败如实报告。
5. 提 PR，说明依赖，以及验证到了什么程度、没验证到什么。
