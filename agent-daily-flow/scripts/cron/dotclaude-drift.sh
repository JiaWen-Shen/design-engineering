#!/usr/bin/env bash
# dotclaude-drift.sh — daily morning check whether ~/dotclaude is behind remote
# Notifies if behind (suggests another device pushed changes overnight).

set -uo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

LOG_DIR="$HOME/Library/Logs/daily-flow"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/dotclaude-drift.log"

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') dotclaude-drift ==="

  cd "$HOME/dotclaude" || { echo "dotclaude not found"; exit 0; }

  git fetch --quiet origin main 2>&1
  BEHIND=$(git rev-list --count HEAD..origin/main 2>/dev/null || echo 0)
  AHEAD=$(git rev-list --count origin/main..HEAD 2>/dev/null || echo 0)

  echo "behind=$BEHIND ahead=$AHEAD"

  if [ "$BEHIND" -eq 0 ]; then
    echo "in sync"
    exit 0
  fi

  # Show latest commits we're missing
  LATEST=$(git log --oneline HEAD..origin/main 2>/dev/null | head -3 | sed 's/^/• /' || echo "?")

  bash "$HOME/dotclaude/scripts/daily-flow/cron/notify-osa.sh" \
    "🔄 dotclaude 落後 remote" \
    "$BEHIND commits behind / $AHEAD ahead" \
    "另一台裝置可能 push 過更新，記得 cd ~/dotclaude && git pull"
} >> "$LOG_FILE" 2>&1
