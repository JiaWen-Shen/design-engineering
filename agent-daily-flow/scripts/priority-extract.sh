#!/usr/bin/env bash
# priority-extract.sh — extract Pending + 🆕 新專案啟動 entries from cross-device-sync ledger
# Output: JSON to stdout
# Usage: bash priority-extract.sh
#   env: LEDGER_PATH (default: standard memory location)

set -euo pipefail

# Auto-detect ledger if not set; takes first match under ~/.claude/projects/*/memory/
if [ -z "${LEDGER_PATH:-}" ]; then
  LEDGER_PATH=$(ls "$HOME"/.claude/projects/*/memory/cross-device-sync.md 2>/dev/null | head -1 || true)
fi

if [ -z "${LEDGER_PATH:-}" ] || [ ! -f "$LEDGER_PATH" ]; then
  printf '{"error": "ledger not found (set LEDGER_PATH env or create ~/.claude/projects/<encoded>/memory/cross-device-sync.md)", "pending": [], "new_projects": []}\n'
  exit 0
fi

# Extract section between two H2 headers using awk
# Args: section start marker, ledger path
extract_section() {
  local start="$1"
  awk -v start="$start" '
    $0 ~ "^## " start { capture=1; next }
    /^## / { capture=0 }
    capture { print }
  ' "$LEDGER_PATH"
}

PENDING_RAW=$(extract_section "🔴 Pending")
NEW_PROJECTS_RAW=$(extract_section "🆕 新專案啟動")

# Count top-level bullet items (lines starting with "- **")
count_items() {
  echo "$1" | grep -c "^- \*\*" || true
}

PENDING_COUNT=$(count_items "$PENDING_RAW")
NEW_PROJECTS_COUNT=$(count_items "$NEW_PROJECTS_RAW")

# For 新專案啟動: filter to entries with status ⏳ (still pending clone)
PENDING_NEW=$(echo "$NEW_PROJECTS_RAW" | awk '
  /^- \*\*/ { if (block && block ~ /⏳/) print block; block=""; }
  /^- \*\*/ { block=$0; next }
  { block = block "\n" $0 }
  END { if (block && block ~ /⏳/) print block }
')
PENDING_NEW_COUNT=$(echo "$PENDING_NEW" | grep -c "^- \*\*" || true)

HOSTNAME_SHORT=$(hostname -s)

jq -n \
  --arg ledger "$LEDGER_PATH" \
  --arg hostname "$HOSTNAME_SHORT" \
  --arg pending_raw "$PENDING_RAW" \
  --arg new_raw "$NEW_PROJECTS_RAW" \
  --arg pending_new "$PENDING_NEW" \
  --argjson pending_count "$PENDING_COUNT" \
  --argjson new_count "$NEW_PROJECTS_COUNT" \
  --argjson pending_new_count "$PENDING_NEW_COUNT" \
  '{
    ledger_path: $ledger,
    hostname: $hostname,
    pending_count: $pending_count,
    pending_raw: $pending_raw,
    new_projects_count: $new_count,
    new_projects_pending_clone_count: $pending_new_count,
    new_projects_pending_clone_raw: $pending_new
  }'
