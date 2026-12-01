#!/usr/bin/env bash
# 把上游 JeoJay127/RapidEFI-Tool 的改动同步进本仓库，但跳过 .github/upstream-sync-protected.txt 里的文件。
# 只改工作区，不提交；提交与 PR 由 workflow 负责。
set -euo pipefail

PROTECTED_FILE=".github/upstream-sync-protected.txt"
REPORT="/tmp/upstream_sync_report.txt"
: > "$REPORT"

[ -f "$PROTECTED_FILE" ] || { echo "::error::缺少 $PROTECTED_FILE"; exit 1; }
# 默认跟 upstream/main；也可用 UPSTREAM_REF 指定某个提交（上游 force-push 后的悬空提交按 SHA 抓）
BASE="${UPSTREAM_REF:-upstream/main}"
git rev-parse --verify -q "$BASE" >/dev/null || { echo "::error::缺少 $BASE，请先 fetch"; exit 1; }

PATTERNS="$(grep -v '^#' "$PROTECTED_FILE" | sed '/^[[:space:]]*$/d' | sed 's/[[:space:]]*$//')"

is_protected() {
  local p="$1" pat
  while IFS= read -r pat; do
    [ -z "$pat" ] && continue
    case "$p" in "$pat"|"${pat%/}"/*) return 0 ;; esac
  done <<< "$PATTERNS"
  return 1
}

UPSTREAM_SHA="$(git rev-parse --short "$BASE")"
echo "上游基准: $UPSTREAM_SHA"

git -c core.quotepath=false ls-tree -r --name-only "$BASE" > /tmp/upstream_files.txt

skipped=0
while IFS= read -r p; do
  if is_protected "$p"; then skipped=$((skipped+1)); continue; fi
  if ! git cat-file -e "HEAD:$p" 2>/dev/null; then
    git checkout "$BASE" -- "$p"
    echo "新增  $p" >> "$REPORT"
  elif [ "$(git rev-parse "HEAD:$p")" != "$(git rev-parse "$BASE:$p")" ]; then
    git checkout "$BASE" -- "$p"
    echo "更新  $p" >> "$REPORT"
  fi
done < /tmp/upstream_files.txt

while IFS= read -r p; do
  if is_protected "$p"; then continue; fi
  if ! grep -qxF "$p" /tmp/upstream_files.txt; then
    git rm -q -- "$p"
    echo "删除  $p" >> "$REPORT"
  fi
done < <(git -c core.quotepath=false ls-files)

echo "跳过（受保护）文件数: $skipped"
if [ -s "$REPORT" ]; then
  echo "本次同步改动 $(wc -l < "$REPORT") 个文件"
  cat "$REPORT"
else
  echo "没有需要同步的改动"
fi
