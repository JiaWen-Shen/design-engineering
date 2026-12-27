#!/usr/bin/env bash
# wip-detector.sh — find repos with significant uncommitted changes
# Output: JSON {repos_over_threshold: [...], total_dirty_files: N}
# Usage: bash wip-detector.sh
#   env: WORK_DIR (default: ~/projects), WIP_THRESHOLD (default: 5)

set -euo pipefail

WORK_DIR="${WORK_DIR:-$HOME/projects}"
WIP_THRESHOLD="${WIP_THRESHOLD:-5}"

if [ ! -d "$WORK_DIR" ]; then
  printf '{"repos_over_threshold": [], "total_dirty_files": 0}\n'
  exit 0
fi

total=0
results=()

while IFS= read -r gitdir; do
  repo=$(dirname "$gitdir")
  name=$(basename "$repo")

  if ! git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then
    continue
  fi

  count=$(git -C "$repo" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  if [ "$count" -gt 0 ]; then
    total=$((total + count))
  fi
  if [ "$count" -ge "$WIP_THRESHOLD" ]; then
    entry=$(jq -n \
      --arg name "$name" \
      --arg path "$repo" \
      --argjson count "$count" \
      '{name: $name, path: $path, dirty_count: $count}')
    results+=("$entry")
  fi
done < <(find "$WORK_DIR" -maxdepth 2 -type d -name ".git" 2>/dev/null)

if [ ${#results[@]} -eq 0 ]; then
  jq -n --argjson total "$total" --argjson threshold "$WIP_THRESHOLD" \
    '{repos_over_threshold: [], total_dirty_files: $total, threshold: $threshold}'
else
  printf '%s\n' "${results[@]}" | jq -s \
    --argjson total "$total" --argjson threshold "$WIP_THRESHOLD" \
    '{repos_over_threshold: ., total_dirty_files: $total, threshold: $threshold}'
fi
