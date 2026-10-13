---
description: 创建一个 g7b 任务（可作为某任务的子任务）。用法 /gjob-new-task <项目号> <标题> [--parent <任务号>] [--priority high|medium|low] [--deadline YYYY-MM-DD] [--desc "<描述>"]
argument-hint: "<项目号> <标题> [--parent <任务号>] [--priority high|medium|low] [--deadline YYYY-MM-DD] [--desc \"<描述>\"]"
allowed-tools: Bash(good7ob pm task create:*), Bash(good7ob pm task get:*), Bash(good7ob pm task list:*), Bash(good7ob pm project get:*)
---

# gjob-new-task

用途：在指定项目里创建一个任务，创建后回读核对。创建完成的任务状态为「未开始」，不会自动开始执行。
参数：`$ARGUMENTS`。
写平台：是（创建任务）。依赖：`good7ob pm task`、`good7ob pm project`；技能 `good7ob-platform-operations`（prd-0121 FP-8）。

## 0. 检查参数

- 必填：**项目号**（纯数字）和**标题**。缺任何一个：说明用法，停止，**不要猜项目**。
- `--priority` 只能是 `high`、`medium`、`low`，缺省 `medium`。`--deadline` 必须是 `YYYY-MM-DD`。`--parent` 必须是纯数字任务号。
- 出现不认识的参数：原样告诉使用者，停止，不要忽略。
- 不要传 `--owner-id`，不替使用者指定负责人。

## 1. 核对项目和父任务（只读）

1. `good7ob pm project get <项目号>`：取不到或已删除：如实报告，停止。
2. 带了 `--parent`：运行 `good7ob pm task get <父任务号> --json`。取不到、已删除：停止。父任务和新任务不在同一个项目：把两个项目号告诉使用者，等使用者确认后才继续。

## 2. 查重（创建前必做）

运行 `good7ob pm task list <项目号> --json`，在**同一项目、未删除**的任务里找名称相同或互相包含的。
- 有疑似重复：列出任务号、名称、状态，**停止**，请使用者决定是新建、还是改用已有任务。不要自行判断「应该是同一个」而不创建，也不要不问就创建。
- 没有：继续。

## 3. 写描述

- 描述只写使用者给出的内容（`--desc`、参数里的说明、本次对话里使用者明确说过的要求）；没有的信息不要编造。
- 没有提供任何描述：描述写「由 /gjob-new-task 创建，创建时未提供描述」，并在汇报里指出。
- 描述控制在 800 字内；更长的内容拆成子任务或之后用备注补充，不要硬塞（过长的描述可能不被完整保存）。

## 4. 创建

```
good7ob pm task create --project-id <项目号> --name "<标题>" --description "<描述>" --priority <优先级> [--deadline <日期>] [--parent-task-id <父任务号>] --json
```

- 只创建这一个任务。命令报错：原样报告，**不要重试创建**（可能已经创建，重试会产生重复），先用第 2 步的查重命令确认是否已存在。
- 认证失效（含「未登录或凭证已失效」）：说明需要先登录，停止，不要重试。

## 5. 回读核对

用返回的任务号运行 `good7ob pm task get <任务号> --json`，逐项核对：名称、描述、项目号、父任务号、优先级、状态（应为 `not_started`）。
- 有不一致：报告具体哪一项不一致，**不要再创建第二个**，也不要改动任务让它「看起来一致」。
- 描述被截断：指出实际保存了多少字，让使用者决定怎么处理。

## 6. 汇报（中文）

输出：任务号、名称、项目、父任务（无写「无」）、优先级、截止日期、状态、描述是否是使用者提供的（还是占位）、是否有疑似重复被你跳过。提示：要执行用 `/gjob-exc-task <任务号>`。

## 规则

- 不修改任何已有任务；不自动开始执行；不指定负责人。
- 只汇报真实返回的结果，不编造任务号或链接。
- 汇报用中文。
