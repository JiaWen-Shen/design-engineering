#!/usr/bin/env bash
# daily-flow-inject.sh
# UserPromptSubmit hook — detect 開工 trigger and inject pre-computed context
# (time budget + today-touched repos + ledger Pending/新專案啟動)

set -euo pipefail

INPUT=$(cat)
PROMPT=$(echo "$INPUT" | jq -r '.prompt // ""')

# Only fire on session-start triggers
if ! echo "$PROMPT" | grep -qE "開始工作|開工|早安|briefing|start work|good morning"; then
  printf '{}\n'
  exit 0
fi

SCRIPTS_DIR="$HOME/dotclaude/scripts/daily-flow"

# Run scripts in parallel — total wall-clock < slowest single one
TIME_BUDGET=$("$SCRIPTS_DIR"/time-budget.sh 2>/dev/null || echo '{}')
TOUCHED=$("$SCRIPTS_DIR"/today-touched.sh 2>/dev/null || echo '{}')
PRIORITY=$("$SCRIPTS_DIR"/priority-extract.sh 2>/dev/null || echo '{}')
WIP=$("$SCRIPTS_DIR"/wip-detector.sh 2>/dev/null || echo '{}')

# Combine into one context block (markdown, easy for the model to read)
CONTEXT=$(jq -n \
  --argjson tb "$TIME_BUDGET" \
  --argjson tt "$TOUCHED" \
  --argjson pe "$PRIORITY" \
  --argjson wp "$WIP" \
  -r '
  "=== Pre-computed Session Context (from daily-flow-inject hook) ===\n" +
  "\n## Time Budget (use this as single source of truth)\n" +
  "- LOCAL now: " + ($tb.local_now // "calibration failed") + "\n" +
  "- LOCAL today: " + ($tb.local_today // "?") + "\n" +
  "- Greeting band: " + ($tb.greeting_band // "?") + " (use 早安/午安/晚安 accordingly)\n" +
  "- Hostname: " + ($pe.hostname // "?") + "\n" +
  "\n## Ledger Priority Items\n" +
  "- Pending (需處理): " + (($pe.pending_count // 0)|tostring) + " 項\n" +
  "- 新專案啟動 (待 clone): " + (($pe.new_projects_pending_clone_count // 0)|tostring) + " 項\n" +
  (if ($pe.pending_count // 0) > 0 then "\n### Pending detail\n" + ($pe.pending_raw // "") else "" end) +
  (if ($pe.new_projects_pending_clone_count // 0) > 0 then "\n### 新專案啟動 — 待 clone detail\n" + ($pe.new_projects_pending_clone_raw // "") else "" end) +
  "\n\n## Today-touched Repos (commit today / dirty / unpushed)\n" +
  (if (($tt.touched_today // []) | length) > 0 then
    ($tt.touched_today | map("- " + .name + " (" + .last_commit + " " + .last_commit_date + ", dirty=" + (.dirty|tostring) + ", unpushed=" + (.unpushed|tostring) + "): " + .last_commit_msg) | join("\n"))
   else "- none" end) +
  "\n\n## WIP Candidates (repos with ≥" + (($wp.threshold // 5)|tostring) + " uncommitted files)\n" +
  (if (($wp.repos_over_threshold // []) | length) > 0 then
    ($wp.repos_over_threshold | map("- " + .name + " (" + (.dirty_count|tostring) + " dirty files): consider `wip:` commit") | join("\n"))
   else "- none (total dirty across all repos: " + (($wp.total_dirty_files // 0)|tostring) + ")" end) +
  "\n\n(Agent: this context is pre-computed. Do NOT re-run time-budget / ledger reads — use the values above directly. Daily summary still needs to be read from daily-summaries/YYYY-MM-DD.md, briefing skill still needs MS Graph fetch.)"
  ')

# Emit as UserPromptSubmit additionalContext
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":%s}}\n' "$(printf '%s' "$CONTEXT" | jq -Rs .)"
