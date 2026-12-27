#!/usr/bin/env bash
# ledger-lint-notify.sh — Sunday weekly ledger hygiene scan
# Notifies if stale Pending or malformed entries found.

set -uo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

LOG_DIR="$HOME/Library/Logs/daily-flow"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/ledger-lint.log"

SCRIPTS_DIR="$HOME/dotclaude/scripts/daily-flow"

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') ledger-lint ==="

  if [ ! -x "$SCRIPTS_DIR/ledger-lint.sh" ]; then
    echo "ledger-lint.sh missing, skip"
    exit 0
  fi

  REPORT=$("$SCRIPTS_DIR/ledger-lint.sh" 2>/dev/null || echo '{}')
  STALE=$(echo "$REPORT" | jq '.summary.stale_pending_count // 0')
  STALE_CLONE=$(echo "$REPORT" | jq '.summary.stale_pending_clone_count // 0')
  MALFORMED=$(echo "$REPORT" | jq '.summary.malformed_count // 0')

  TOTAL=$((STALE + STALE_CLONE + MALFORMED))
  echo "stale_pending=$STALE stale_clone=$STALE_CLONE malformed=$MALFORMED"

  if [ "$TOTAL" -eq 0 ]; then
    echo "ledger clean, no notify"
    exit 0
  fi

  bash "$HOME/dotclaude/scripts/daily-flow/cron/notify-osa.sh" \
    "📋 Ledger 衛生掃" \
    "$STALE stale Pending / $STALE_CLONE 待 clone / $MALFORMED malformed" \
    "週日大掃除：跟 Claude 說「跑 ledger-lint」"
} >> "$LOG_FILE" 2>&1
