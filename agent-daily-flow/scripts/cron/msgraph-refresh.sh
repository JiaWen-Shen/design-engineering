#!/usr/bin/env bash
# msgraph-refresh.sh — periodic MS Graph token silent refresh
# Called by launchd every ~50min to prevent 401 at 開工 time.
# Silent on success. Notifies only on hard failure.

set -uo pipefail

# Ensure typical PATH (launchd has a minimal env)
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

LOG_DIR="$HOME/Library/Logs/daily-flow"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/msgraph-refresh.log"

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') msgraph-refresh ==="
  if [ -x "$HOME/.claude/skills/morning-briefing/scripts/preflight.sh" ]; then
    bash "$HOME/.claude/skills/morning-briefing/scripts/preflight.sh" > /tmp/preflight-cron.json 2>&1
    RC=$?
    if [ $RC -ne 0 ]; then
      echo "preflight failed rc=$RC"
      bash "$HOME/dotclaude/scripts/daily-flow/cron/notify-osa.sh" \
        "MS Graph token" \
        "Silent refresh failed" \
        "preflight.sh rc=$RC — 開工時可能需手動 refresh"
    else
      # Check for silent_refresh_failed in errors
      if grep -q "silent_refresh_failed" /tmp/preflight-cron.json 2>/dev/null; then
        echo "silent refresh failed (in JSON errors)"
        bash "$HOME/dotclaude/scripts/daily-flow/cron/notify-osa.sh" \
          "MS Graph token" \
          "Refresh 失敗" \
          "GPDH secret 可能過期，需手動更新"
      else
        echo "OK"
      fi
    fi
  else
    echo "preflight.sh not found, skipping"
  fi
} >> "$LOG_FILE" 2>&1
