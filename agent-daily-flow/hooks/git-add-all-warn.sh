#!/usr/bin/env bash
# git-add-all-warn.sh
# PreToolUse:Bash hook — warn when agent tries `git add -A` / `git add .` / `git add --all`
# Per CLAUDE.md rule: 不用 git add .，明確指定檔案
# Emits additionalContext (does NOT block) — agent decides if exception is warranted.

set -euo pipefail

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // ""')

# Match the three blanket-add forms; require word boundary so we don't false-fire on `git add foo`
if echo "$COMMAND" | grep -qE '\bgit add[[:space:]]+(-A|\.|--all)([[:space:]]|$)'; then
  MSG="⚠️ 偵測到 \`git add -A / . / --all\` — 規則是明確指定檔案。例外時機：① initial commit 整批 import ② 你已經知道沒有不該進去的檔。若這次有明確理由，繼續執行；否則改 \`git add <file1> <file2>\` 避免誤加 secret/大檔。"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":%s}}\n' "$(printf '%s' "$MSG" | jq -Rs .)"
else
  printf '{}\n'
fi
