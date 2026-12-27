#!/usr/bin/env bash
# gh-repo-create-ledger.sh
# PostToolUse:Bash hook — detect `gh repo create` and append draft entry to ledger.
# Agent receives additionalContext with TODO markers to fill.

set -euo pipefail

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // ""')

# Only act on gh repo create
if ! echo "$COMMAND" | grep -qE '\bgh repo create\b'; then
  printf '{}\n'
  exit 0
fi

# Reject if `gh repo create` appears inside a string literal (commit messages, echo, etc.)
# Match only when it's an actual command: at start, or after && / ; / |
# Quick test: if the command starts with anything that takes message args, bail.
TRIMMED=$(echo "$COMMAND" | sed -E 's/^[[:space:]]+//')
case "$TRIMMED" in
  git\ commit*|git\ rebase*|git\ merge*|cat\ *|echo\ *|printf\ *|git\ tag\ -a*)
    printf '{}\n'
    exit 0
    ;;
esac

# Heredoc body (`<<EOF`/`<<'EOF'`) means the gh phrase is likely inside string content
if echo "$COMMAND" | grep -qE '<<-?[[:space:]]*'\''?[A-Z]'; then
  printf '{}\n'
  exit 0
fi

if [ -z "${LEDGER_PATH:-}" ]; then
  LEDGER_PATH=$(ls "$HOME"/.claude/projects/*/memory/cross-device-sync.md 2>/dev/null | head -1 || true)
fi

if [ -z "${LEDGER_PATH:-}" ] || [ ! -f "$LEDGER_PATH" ]; then
  printf '{}\n'
  exit 0
fi

WORK_DIR="${WORK_DIR:-$HOME/projects}"
# Render WORK_DIR with $HOME → ~ for display readability
WORK_DIR_DISPLAY=$(echo "$WORK_DIR" | sed "s|^$HOME|~|")

# Parse repo name — token after "gh repo create"
REPO_FULL=$(echo "$COMMAND" | sed -nE 's/.*gh repo create[[:space:]]+([^[:space:]]+).*/\1/p')

if [ -z "$REPO_FULL" ]; then
  printf '{}\n'
  exit 0
fi

# Reject placeholder syntax (likely from docs / commit messages, not a real invocation)
case "$REPO_FULL" in
  *\<*|*\>*|*\?*|--*)
    printf '{}\n'
    exit 0
    ;;
esac

# Split account/name (if account/ prefix exists)
if [[ "$REPO_FULL" == */* ]]; then
  ACCOUNT="${REPO_FULL%%/*}"
  REPO_NAME="${REPO_FULL##*/}"
else
  ACCOUNT="<account>"
  REPO_NAME="$REPO_FULL"
fi

# Detect visibility
if echo "$COMMAND" | grep -q '\-\-private'; then
  VISIBILITY="private"
elif echo "$COMMAND" | grep -q '\-\-public'; then
  VISIBILITY="public"
else
  VISIBILITY="?"
fi

# Dedup: skip if repo already in ledger
if grep -qF "${ACCOUNT}/${REPO_NAME}" "$LEDGER_PATH"; then
  CTX="📝 偵測到 \`gh repo create ${REPO_FULL}\` — 但 ledger 已有此 repo entry，跳過自動草擬。請手動確認 ledger 是否需要更新。"
  printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":%s}}\n' "$(printf '%s' "$CTX" | jq -Rs .)"
  exit 0
fi

DATE=$(date +%Y-%m-%d)
HOSTNAME_SHORT=$(hostname -s)

# Build draft entry
DRAFT=$(cat <<EOF

- **$DATE \`$HOSTNAME_SHORT\`**：開了 \`$REPO_NAME\`（類型：[TODO: agent fill — standalone / monorepo / 個人 skill / 團隊 skill]）
  - Remote: \`$ACCOUNT/$REPO_NAME\` ($VISIBILITY)
  - 本機: \`$WORK_DIR_DISPLAY/$REPO_NAME/\`
  - 另一台 catch-up:
    \`\`\`bash
    cd $WORK_DIR_DISPLAY && gh repo clone $ACCOUNT/$REPO_NAME
    \`\`\`
  - 用途：[TODO: agent fill]
  - 狀態：⏳ 等另一台 clone
EOF
)

# Insert draft after "### Entries" line in ledger (python — bsd awk can't take multi-line -v)
TMP=$(mktemp)
set +e
DRAFT="$DRAFT" python3 - "$LEDGER_PATH" "$TMP" <<'PY'
import os, sys
draft = os.environ['DRAFT']
src, dst = sys.argv[1], sys.argv[2]
inserted = False
with open(src) as f, open(dst, 'w') as out:
    for line in f:
        out.write(line)
        if not inserted and line.rstrip('\n') == '### Entries':
            out.write(draft + '\n')
            inserted = True
sys.exit(0 if inserted else 1)
PY
PY_RC=$?
set -e

if [ "$PY_RC" -eq 0 ] && grep -qF "${ACCOUNT}/${REPO_NAME}" "$TMP"; then
  mv "$TMP" "$LEDGER_PATH"
  CTX="🆕 偵測到新 repo \`${ACCOUNT}/${REPO_NAME}\` (${VISIBILITY})。已自動草擬 ledger entry — 請補上「類型」和「用途」兩個 TODO 欄位（ledger: ${LEDGER_PATH}）。"
else
  rm -f "$TMP"
  CTX="⚠️ 偵測到 \`gh repo create ${REPO_FULL}\` 但 ledger 沒有 \`### Entries\` section，無法自動插入。請手動加 entry。"
fi

printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":%s}}\n' "$(printf '%s' "$CTX" | jq -Rs .)"
