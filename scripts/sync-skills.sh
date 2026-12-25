#!/usr/bin/env bash
# 把 g7b-cli 里的 skill 同步到本库 skills/。
# 原件在 g7b-cli 的 assets/skills/，本库只放发布用的副本，不在这里直接改。
#
# 用法：
#   scripts/sync-skills.sh <g7b-cli 目录> [<git 引用，默认 origin/main>]   同步
#   scripts/sync-skills.sh --check <g7b-cli 目录> [<git 引用>]              只比对，不一致时退出码 1
set -euo pipefail

check=0
if [ "${1-}" = "--check" ]; then check=1; shift; fi
cli_dir=${1:?用法：scripts/sync-skills.sh [--check] <g7b-cli 目录> [<git 引用>]}
ref=${2:-origin/main}
here=$(cd "$(dirname "$0")/.." && pwd)

git -C "$cli_dir" rev-parse --verify -q "$ref^{commit}" >/dev/null || { echo "g7b-cli 里没有 $ref" >&2; exit 2; }
commit=$(git -C "$cli_dir" rev-parse --short "$ref")

status=0
for path in $(git -C "$cli_dir" ls-tree -r --name-only "$ref" assets/skills/); do
  rel=${path#assets/skills/}
  dest="$here/skills/$rel"
  if [ "$check" = 1 ]; then
    if ! git -C "$cli_dir" show "$ref:$path" | cmp -s - "$dest"; then
      echo "不一致：skills/$rel（g7b-cli $commit）"; status=1
    fi
  else
    mkdir -p "$(dirname "$dest")"
    git -C "$cli_dir" show "$ref:$path" > "$dest"
    echo "已同步：skills/$rel ← g7b-cli $commit"
  fi
done
[ "$check" = 1 ] && [ "$status" = 0 ] && echo "skills/ 与 g7b-cli $commit 一致"
exit $status
