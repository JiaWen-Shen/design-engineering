#!/usr/bin/env bash
# today-touched.sh — list git repos touched today (last commit date == today, OR working tree dirty)
# Output: JSON array to stdout
# Usage: bash today-touched.sh
#   env: WORK_DIR (default: ~/projects)

set -euo pipefail

WORK_DIR="${WORK_DIR:-$HOME/projects}"
TODAY=$(date +%Y-%m-%d)

if [ ! -d "$WORK_DIR" ]; then
  printf '{"touched_today": [], "error": "WORK_DIR not found: %s"}\n' "$WORK_DIR"
  exit 0
fi

# Find all .git directories at depth 2 (each immediate subdir of WORK_DIR)
results=()
while IFS= read -r gitdir; do
  repo=$(dirname "$gitdir")
  name=$(basename "$repo")

  # Skip if repo is broken / no HEAD
  if ! git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then
    continue
  fi

  # Last commit date (UTC)
  last_commit_date=$(git -C "$repo" log -1 --format=%cs 2>/dev/null || echo "")
  last_commit_hash=$(git -C "$repo" log -1 --format=%h 2>/dev/null || echo "")
  last_commit_msg=$(git -C "$repo" log -1 --format=%s 2>/dev/null | head -c 80 || echo "")

  # Dirty?
  if git -C "$repo" status --porcelain 2>/dev/null | grep -q .; then
    dirty=true
    dirty_count=$(git -C "$repo" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  else
    dirty=false
    dirty_count=0
  fi

  # Unpushed?
  unpushed=$(git -C "$repo" log @{u}.. --oneline 2>/dev/null | wc -l | tr -d ' ' || echo 0)

  # Only include if commit today OR dirty OR has unpushed
  if [ "$last_commit_date" = "$TODAY" ] || [ "$dirty" = "true" ] || [ "$unpushed" -gt 0 ]; then
    entry=$(jq -n \
      --arg name "$name" \
      --arg path "$repo" \
      --arg hash "$last_commit_hash" \
      --arg msg "$last_commit_msg" \
      --arg date "$last_commit_date" \
      --argjson dirty "$dirty" \
      --argjson dirty_count "$dirty_count" \
      --argjson unpushed "$unpushed" \
      '{name: $name, path: $path, last_commit: $hash, last_commit_date: $date, last_commit_msg: $msg, dirty: $dirty, dirty_count: $dirty_count, unpushed: $unpushed}')
    results+=("$entry")
  fi
done < <(find "$WORK_DIR" -maxdepth 2 -type d -name ".git" 2>/dev/null)

# Combine results
if [ ${#results[@]} -eq 0 ]; then
  jq -n '{touched_today: []}'
else
  printf '%s\n' "${results[@]}" | jq -s '{touched_today: .}'
fi
