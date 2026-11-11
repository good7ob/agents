---
description: 核对本机采集有没有漏记：有平台活动却没有汇总、起止时间相同、涉及编号为空，只列出不补写（只读）。后面可写日期，如 /gjob-trace、/gjob-trace 昨天、/gjob-trace 10月12日
argument-hint: "[今天|昨天|日期]"
allowed-tools: Bash(good7ob log list:*), Bash(TZ=Asia/Tokyo date:*), Read, Glob, Grep
---

# gjob-trace

用途：核对采集 hook（`.claude/hooks/trace.sh`）有没有漏记或记坏，是 `/gjob-rpt` 的配套命令。**只列出问题，不自动补写，不修改任何文件，不写平台。**
参数：`$ARGUMENTS` 是一段提示词，说明核对哪一天，**什么都不写就是今天**。认：今天 / `today`、昨天、`2026-10-12`、`10月12日`。日期按日本时间（JST，UTC+9）；看不出是哪天（如只写了「上次」）：说明可以怎么写，停止，不要猜。
写平台：否。依赖：本机采集目录 `.claude/trace/`、`.claude/hooks/hook.log`、`good7ob log list`（prd-0121 FP-5，`rp-gjob-rpt-0036`）。

采集文件：`.claude/trace/<会话>.events.jsonl`（事件流，每行一个事件，时间 `t` 是 epoch 秒）和 `.claude/trace/<会话>.summary.json`（汇总，字段 `started_at`、`ended_at`、`duration_s`、`refs.tasks/projects/sessions`、`prompts`、`tools`、`last_message`）。事件里 `"k":"cli"` 表示执行过 good7ob 命令行（平台活动）。

## 1. 找出当天的会话

- 用 `TZ=Asia/Tokyo date +%F` 取今天的日本日期，再换算要核对的那天。
- 用 Glob 找 `.claude/trace/*.events.jsonl`。目录不存在或一个文件都没有：说明「本机没有采集数据」，并列出可能原因（`settings.local.json` 里没有注册 `trace.sh` 的 UserPromptSubmit / PreToolUse / Stop 三个 hook；hook 只在**新开的会话**里生效；已安装 `jq`？），到第 4 步，不要再往下推测。
- 对每个事件文件，用 Read（`limit` 1）读第一行，把 `t` 加 9 小时换成日本时间，**首个事件落在那一天的**才属于当天的会话。会话号取文件名去掉 `.events.jsonl`。

## 2. 逐个会话检查三件事

对当天的每个会话：

| 检查 | 怎么判断 | 常见原因 |
|---|---|---|
| **有平台活动却没有汇总** | 事件文件里有 `"k":"cli"`（用 Grep 计数），但没有同名的 `.summary.json` | 会话还在进行中（汇总在每轮结束时写）；会话被中断，Stop hook 没触发；汇总写入失败（见第 4 步） |
| **起止时间相同** | 汇总里 `started_at` 等于 `ended_at`（`duration_s` 为 0） | 只有一次命令行调用就结束；或汇总来自只有一个事件的会话 |
| **涉及编号为空** | 汇总里 `refs.tasks`、`refs.projects`、`refs.sessions` 都是空数组 | 只执行了不带编号的命令（如 `whoami`）；命令写法没被识别（编号必须写成 `--task-id 1883`、`--task 1883`、`task get 1883` 这类形式） |

- 没有 `"k":"cli"` 的会话**不是问题**（没有平台活动就不产生汇总，这是设计），不要列。
- 读不出来的文件（JSON 损坏、字段缺失）：作为问题列出，原因写「汇总文件无法解析」，不要自己修。

## 3. 对账平台（可选）

用于发现「平台上有记录，本机却没有对应汇总」：
- 运行 `good7ob log list --start-date <那天前一天> --end-date <那天后一天> --limit 100 --json`（日期过滤按 UTC 日、不含结束日，所以前后各放宽一天，再在本机按日本时间筛出当天；用 `completedAt`，没有则 `createdAt`，加 9 小时）。
- 对当天每条日志的 `taskId`：当天所有汇总的 `refs.tasks` 里都没有它的，列为「平台有工作日志，本机无汇总」。这通常说明那次工作不是在本机这个目录下做的、或 hook 没生效，**不一定是漏记**，措辞要留有余地。
- 未登录或凭证失效（含「未登录或凭证已失效」）：这一步跳过并注明，不要重试，其余检查照常输出。

## 4. 采集故障记录

用 Grep 在 `.claude/hooks/hook.log` 里找 `[trace] FAILED`，只取日期为核对那天的行。有：逐行列出，并写「这些时段本次可能漏记」。文件不存在或没有：写「hook.log 里没有采集失败记录」。

## 5. 输出

先写一行范围：核对的日期、会话数（当天有平台活动的）、发现的问题数。

问题用表格，每个问题一行，列：**会话 | 问题 | 原因（推测要写明是推测） | 建议**。建议只写使用者可以做的事（如「手工补一条 `good7ob log save`」「检查 hook 配置」），**不要替使用者执行**。

没有问题时写「未发现问题」，并写明核对了几个会话。

## 规则

- 只读：不补写汇总、不改 `.claude/trace/` 里的文件、不写平台。
- 只汇报读到的内容；原因是推测的要写「可能」，不要编造。
- 这个命令只核对采集的**完整性**，不判断汇总的内容对不对。
- 汇报用中文。
