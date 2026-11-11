---
description: 清理已合并的本地 worktree 和远端分支。不带参数直接执行；写「演练」只列清单不删。如 /gjob-workspace-clean、/gjob-workspace-clean backend、/gjob-workspace-clean 演练
argument-hint: "[仓库名，缺省扫描全部] [演练]"
allowed-tools: Bash(git status:*), Bash(git log:*), Bash(git fetch:*), Bash(git rev-parse:*), Bash(git branch:*), Bash(git worktree:*), Bash(git ls-remote:*), Bash(git push:*), Bash(git remote:*), Bash(gh pr list:*), Bash(gh pr view:*), Bash(find:*), Bash(ls:*)
---

# gjob-workspace-clean

用途：清理**已合并**的东西——本地 worktree（连同它的本地分支）和远端分支。本组织已关闭 GitHub Actions，且合并一律用 squash，所以**不能用 `git branch --merged` 判断**，一律以 GitHub 上的 PR 状态为准。

参数：`$ARGUMENTS`
- 仓库名（如 `backend`、`front-web`、`g7b-cli`）：只处理这一个仓库；缺省扫描全部。
- 出现「演练」或 `--dry-run`：**只列清单，不删任何东西。**
- **其余情况（包括完全不带参数）直接执行删除**；「执行」「--yes」仍可写，等同默认。
- 安全靠下面的判定规则兜底：只删「已合并且 SHA 一致且无未提交改动」的；任何一项判断不了都保留。

写平台：是（默认会删 worktree、删本地分支、删远端分支；「演练」时不写）。依赖：`git`、`gh`。

## 0. 找仓库（只读）

在 `/Users/yangjian/Documents/work/good7ob` 下找主检出（`.git` 是**目录**，worktree 的 `.git` 是文件，不算）：

```bash
find source-code tools docs -maxdepth 3 -name .git -type d -not -path '*/node_modules/*' | sed 's#/\.git$##'
```

- 名字带 `-wt`、`-wt-*` 或位于 `.worktrees`、`_wt` 里的是 worktree 目录，不是仓库，不单独处理，通过主仓库的 `git worktree list` 发现。
- 每个仓库 `git remote get-url origin`、`gh repo view --json nameWithOwner,defaultBranchRef` 取远端和默认分支（`main` / `dev`，以 `gh pr list --state merged -L 5 --json baseRefName` 的最近合并为准）。没有 origin 的仓库跳过并说明。
- 每个仓库先 `git fetch origin --prune`。

## 1. 本地 worktree 清单（只读）

对每个仓库 `git worktree list --porcelain`，**跳过主检出**和「detached HEAD」的 worktree。对其余每个分支 `B`：

1. `gh pr list --head B --state merged --json number,headRefOid,mergedAt,baseRefName -L 5`，取最近一条；没有已合并 PR → **保留**（未合并或没建过 PR）。
2. 对比本地 worktree 的 `HEAD` 与 PR 的 `headRefOid`：
   - 相等 → 合并的就是这份代码，可清理；
   - 本地有 PR 之外的新提交（`headRefOid` 不是 `HEAD` 的祖先，或 `HEAD` 更新）→ **保留**，标「合并后又有新提交」；
   - 本地 `HEAD` 是 `headRefOid` 的祖先（落后）→ 内容已全部在 PR 里，可清理。
3. `git -C <worktree> status --porcelain`（含未跟踪文件）非空 → **保留**，标「有未提交改动」，并列出前几行。
4. 同一分支还有 OPEN 的 PR（`gh pr list --head B --state open`）→ **保留**。
5. 分支名等于默认分支或 `main`/`dev`/`master` → 永远保留。

## 2. 远端分支清单（只读）

对每个仓库：`gh pr list --state merged --json number,headRefName,headRefOid,baseRefName,headRepositoryOwner -L 300`，再 `git ls-remote --heads origin` 取远端现存分支。对每个远端仍存在的 `headRefName`：

1. 只处理**同仓库**的分支（`headRepositoryOwner` 与本仓库 owner 一致）；来自 fork 的不动。
2. 排除：默认分支、`main`/`dev`/`master`、以及任何是其他 OPEN PR 的 base 的分支。
3. 远端分支当前 SHA 必须**等于**该 PR 的 `headRefOid`；不等 → **保留**，标「合并后又有新提交」（防止误删后续工作）。
4. 同名分支若有 OPEN PR → 保留。
5. 被某个仍保留的本地 worktree 使用的远端分支，也先保留（本地处理完才该删）；本次清理中本地 worktree 被清理的，则对应远端分支可一并删除。

## 3. 展示清单

按仓库分组，用表格列出，每行：仓库、分支、PR 号、合并时间、动作（**删** / **保留 + 原因**）。末尾给汇总：将删除 N 个 worktree、N 个本地分支、N 个远端分支；保留 N 个及原因分布。

带「演练」/`--dry-run` → 到这里结束，并提示：`确认清单无误后运行 /gjob-workspace-clean 真删`。**否则不停下，直接进入第 4 步**（清单随汇报一并给出）。

## 4. 执行删除（默认；「演练」时跳过）

按仓库、按清单**逐个**执行，不做清单外的事：

1. 删 worktree：`git worktree remove <路径>`。**不加 `--force`**；被拒绝（有改动、被锁）就保留并记录原因，不要强删。
2. 删本地分支：`git branch -D <分支>`（squash 合并后 `-d` 会拒绝，这里已经按 PR 核对过，所以用 `-D`；仅限第 1 步里已确认合并的分支）。
3. 删远端分支：`git push origin --delete <分支>`。失败（已不存在、被保护）就记录，不重试。
4. 每个仓库结束 `git worktree prune`。
5. 删除后回读：`git worktree list` 与 `git ls-remote --heads origin` 确认目标确实消失，不能只信退出码。

不处理：
- 未合并、有未提交改动、有新提交的任何东西；
- 本地存在但没有 worktree 的分支（本命令不扫这类；需要时让使用者另行指定）；
- `_wt/`、`.worktrees/` 等目录下**非 git worktree** 的普通文件夹。

## 5. 汇报（中文）

- 扫描了哪些仓库；每个仓库删了什么（worktree / 本地分支 / 远端分支），数量与名称。
- 保留的及原因（有未提交改动、合并后有新提交、PR 未合并……），**有未提交改动的要显著列出**，让使用者自己处理。
- 失败项与原因。
- 「演练」时：明确写「本次只演练，未删除任何东西」。

## 规则

- 默认执行删除；带「演练」/`--dry-run` 时绝不删除。
- 不 force：不用 `git worktree remove --force`、不 force push、不删默认分支。
- 以 PR 的 `headRefOid` 核对 SHA，不能只凭分支名判断「已合并」。
- 有任何一项判断不了，**保留**并说明。
- 汇报用中文。
