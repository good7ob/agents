---
description: 回顾一段时间的成果（只读）：GitHub 代码行与 PR、good7ob 上的任务和动态。如 /gjob-recap 昨天、/gjob-recap 上周、/gjob-recap 上个月、/gjob-recap 2026-10-01 2026-10-07
argument-hint: "[昨天|上周|上个月|<开始日期> <结束日期>] [--file]"
allowed-tools: Bash(gh api:*),Bash(gh pr list:*), Bash(gh repo list:*), Bash(good7ob log list:*), Bash(good7ob pm activity:*), Bash(good7ob pm task get:*), Bash(good7ob whoami:*), Bash(TZ=Asia/Tokyo date:*), Bash(python3:*), Read, Write, Glob
---

# gjob-recap

用途：回顾指定时间段里，我在 GitHub 上的代码行和 PR、在 good7ob 上的任务和动态。每次都是常用三个范围之一，或一段自定义日期。只读，不修改任何平台或仓库数据。

参数：`$ARGUMENTS`（没写范围时默认 `昨天`）。认这些说法（中英文都行）：
- `昨天` / `yesterday`：昨天一整天。
- `上周` / `last week`：上一个自然周，周一到周日（不是最近 7 天）。
- `上个月` / `last month`：上一个自然月，从 1 号到月末。
- 日期区间：`2026-10-01 2026-10-07`、`2026-10-01~2026-10-07`、`10月1日 到 10月7日`，两端都包含。只给一个日期则只看那一天。
- `--file`：把报告同时写入 `.claude/gjob/recap/<开始>_<结束>.md`（用 Write 工具）；不带则只在对话里输出。

写平台：否。依赖：`gh`（GitHub 登录账号即「我」）、`good7ob`（登录凭证即「我」）。

## 0. 确定范围

1. 用 `TZ=Asia/Tokyo date +%F` 取今天的日本日期，所有日期都按日本时间（JST，UTC+9）算和显示。
2. 用 `python3` 算出开始和结束日期（不要手算）：昨天 = 今天 -1 天；上周 = 本周周一往前 7 天到周日；上个月 = 上一个自然月。
3. 参数里没有范围（空，或只有 `--file`）：按 `昨天` 处理，并在报告「范围」一节注明「未指定范围，默认昨天」。写了范围但看不出是哪个、或区间开始晚于结束：说明可以怎么写，停止，不要猜。
4. 取范围时各来源都要**多取前后各一天**，之后再按日本时间精确筛选（见第 1、2 步）。

## 1. GitHub：代码行与 PR

1. `gh repo list good7ob --limit 100 --json name` 取仓库列表，逐个仓库处理。
2. 对每个仓库：`gh pr list --repo good7ob/<仓库> --author @me --state merged --search "merged:<开始-1天>..<结束+1天>" --json number,title,url,additions,deletions,mergedAt -L 200`。
3. 把 `mergedAt`（UTC）换成日本时间，只保留日本时间日期落在范围内的 PR。
4. **代码行不含测试文件**。`gh pr list` 给的 `additions`/`deletions` 含测试，不能直接用；对每个保留下来的 PR 逐文件统计：
   - 取文件清单：`gh api --paginate "repos/good7ob/<仓库>/pulls/<编号>/files?per_page=100" --jq '.[]|[.filename,.additions,.deletions]|@tsv'`（只读 GET）。单个请求超时就重试一次，仍失败则该 PR 在报告里标「文件清单取不到，行数 —」，不要退回用含测试的总数。
   - 用 `python3` 判断并剔除测试文件，命中任一条即算测试：
     - 路径中间目录名是 `test`、`tests`、`__tests__`、`__mocks__`、`e2e`、`playwright`、`integration_test` 之一（如 `src/test/...`、`e2e/...`、Flutter 的 `test/...`）；
     - 文件名匹配 `*.test.*`、`*.spec.*`、`*Test.java`、`*Tests.java`、`*_test.dart`、`test_*.py`。
   - 代码行 = 剔除测试后各 PR 的新增、删除之和；PR 列表里的 +行/-行 也用剔除后的数。每个仓库单独列，并写合计。
   - 同时保留「已排除的测试行」（新增/删除）按仓库汇总，只作为表格最后一列的参考，不计入净增。
   - 文档、SQL 迁移、i18n 文案、锁文件、terraform 不算测试，照常计入。
5. 同时统计范围内**新开**的 PR 数：`--state all --search "created:..."`，同样按日本时间筛选，只计数不计行数。
6. **局限，必须写进报告**：直接推送到分支、没有走 PR 的提交不计入代码行。

## 2. good7ob：任务与动态

### 2.1 找出范围内做过的任务

1. 平台工作日志：`good7ob log list --start-date <开始-1天> --end-date <结束+1天> --limit 100 --page <页> --json`，翻页直到取满 `total` 或不足一页；最多 10 页，超过则报告写「已达页数上限，结果不完整」。
2. 本机按 `completedAt`（没有则 `createdAt`）换成日本时间，只保留范围内的记录。
3. 得到的 `taskId` 去重，就是**候选任务集**。没有 `taskId` 的记录单独计数。
4. 未登录或凭证失效：说明需要先登录，停止，不要重试。

### 2.2 每个候选任务取动态

1. 对每个候选任务：`good7ob pm activity --task <任务号> --page-size 200 --json`（分页模式；`--limit` 只用于游标模式，不要用）。循环翻页直到取完。
2. 把 `createdAt`（UTC）换成日本时间，只保留范围内的动态。
3. 任务名取动态里的 `taskName`；取不到时再用 `good7ob pm task get <任务号> --json`。
4. **完成的任务** = 范围内 `toStatus = completed` 的动态（`TASK_COMPLETED` 或状态变更）。以动态时间为完成时间，不要用别的字段顶替。
5. 动态按 `type` 统计条数（如 `WORK_RECORD_CREATED`、`STATUS_CHANGED`、`COMMENT_POSTED`）。

## 3. 报告

按这个顺序输出，每节都要有，没有内容就写「无」：

1. **范围**：区间（日本时间）和它覆盖的天数。
2. **代码与 PR**：
   - 表格：仓库 | 合并 PR 数 | 新开 PR 数 | 新增行 | 删除行 | 净增 | 已排除测试行（+/−）。最后一行合计。新增/删除/净增均不含测试文件。
   - PR 列表：编号、标题、合并时间（JST `MM-DD HH:mm`）、+行 / -行（不含测试），按合并时间升序。
   - 净增特别大时（单 PR 超过 1 万行，如整合 PR），在表后用一行点出，避免误读。
3. **任务**：
   - 完成的任务：任务号（写展示号：动态里没有时用 `good7ob pm task get <内部编号> --json` 的 `displayNo`，取不到写 `#内部编号`；子任务没有组织级任务号，不要自己拼）、任务名、完成时间（JST）。
   - 做过但未完成的任务：任务号（写法同上）、任务名、范围内最后一条动态的状态。
   - 没有 `taskId` 的工作日志条数。
4. **动态**：各任务的动态条数，以及按类型的合计。只列条数，不把动态原文全部搬进报告。
5. **汇总**：工作日志条数、涉及任务数、完成任务数、合并 PR 数、代码净增行。

## 4. 必须写的说明

- 代码行只统计合并进仓库的 PR；直接推送、未走 PR 的代码不计入。
- 代码行已剔除测试文件（判定规则见第 1 步）；同一段代码在多个 PR 里反复修改会重复计数，所以这是 PR 的改动量，不是仓库代码的净增。
- 任务只来自范围内有工作日志或动态的任务；只改了状态但没留日志、也没有动态的任务会漏掉。
- 日期按日本时间切分；GitHub 与平台的时间原始是 UTC，已换算。
- 只汇报命令输出里真实存在的内容；拿不到的数据写「—」，不估算。

## 5. 输出

- 默认只在对话里输出，用中文。
- 带 `--file`：用 Write 工具写入 `.claude/gjob/recap/<开始>_<结束>.md`，告诉使用者路径；同名文件已存在时先说明将覆盖。

## 规则

- 只读：不执行任何创建、更新、删除命令；不 `git push`、不改任何仓库。
- 命令失败时原样报告错误，不要改用别的方式拼出结果。
- 不打印任何凭证或密钥。
