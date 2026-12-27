#!/usr/bin/env bash
# work-reminder.sh — weekday 17:30 收工 reminder
# Notifies only if there are dirty / unpushed repos worth committing.

set -uo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

LOG_DIR="$HOME/Library/Logs/daily-flow"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/work-reminder.log"

SCRIPTS_DIR="$HOME/dotclaude/scripts/daily-flow"

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') work-reminder ==="

  if [ ! -x "$SCRIPTS_DIR/today-touched.sh" ]; then
    echo "today-touched.sh missing, skip"
    exit 0
  fi

  TOUCHED_JSON=$("$SCRIPTS_DIR/today-touched.sh" 2>/dev/null || echo '{}')
  DIRTY_COUNT=$(echo "$TOUCHED_JSON" | jq '[.touched_today[]? | select(.dirty == true)] | length' 2>/dev/null || echo 0)
  UNPUSHED_COUNT=$(echo "$TOUCHED_JSON" | jq '[.touched_today[]? | select(.unpushed > 0)] | length' 2>/dev/null || echo 0)

  echo "dirty=$DIRTY_COUNT unpushed=$UNPUSHED_COUNT"

  if [ "$DIRTY_COUNT" -eq 0 ] && [ "$UNPUSHED_COUNT" -eq 0 ]; then
    echo "all clean, no notify"
    exit 0
  fi

  # Build dirty repo list (top 3)
  TOP=$(echo "$TOUCHED_JSON" | jq -r '[.touched_today[]? | select(.dirty == true or .unpushed > 0)] | .[0:3] | map(.name) | join(", ")' 2>/dev/null || echo "?")

  bash "$HOME/dotclaude/scripts/daily-flow/cron/notify-osa.sh" \
    "🌙 該收工了" \
    "$DIRTY_COUNT 個 repo dirty，$UNPUSHED_COUNT 個有未 push commit" \
    "${TOP}... 跟 Claude 說「準備收工」"
} >> "$LOG_FILE" 2>&1
