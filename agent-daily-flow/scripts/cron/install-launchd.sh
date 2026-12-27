#!/usr/bin/env bash
# install-launchd.sh — render + install daily-flow launchd agents
# Substitutes __HOME__ / __SCRIPTS_DIR__ / com.user. in templates, then loads.
# Idempotent: unloads old versions before reload.
#
# Layout assumption: this script lives at <repo>/scripts/cron/
# Plist templates live at <repo>/LaunchAgents/com.user.daily-flow.*.plist

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS_DIR="$(dirname "$SCRIPT_DIR")"          # <repo>/scripts
REPO_ROOT="$(dirname "$SCRIPTS_DIR")"           # <repo>
TEMPLATE_DIR="$REPO_ROOT/LaunchAgents"

DST_DIR="$HOME/Library/LaunchAgents"
USER_SHORT="$(whoami)"
# Allow override via env to keep label stable across machines
LABEL_USER="${LABEL_USER:-$USER_SHORT}"

mkdir -p "$DST_DIR"

echo "Source templates: $TEMPLATE_DIR"
echo "Scripts dir:      $SCRIPTS_DIR"
echo "Install to:       $DST_DIR"
echo "Label prefix:     com.$LABEL_USER.daily-flow.*"
echo ""

for tpl in "$TEMPLATE_DIR"/com.user.daily-flow.*.plist; do
  base_tpl=$(basename "$tpl")
  base_out=$(echo "$base_tpl" | sed "s|^com\.user\.|com.${LABEL_USER}.|")
  label="${base_out%.plist}"
  dst="$DST_DIR/$base_out"

  echo "--- $label ---"

  # Unload existing variants (both new label and template label)
  for old_label in "$label" "${base_tpl%.plist}"; do
    if launchctl list 2>/dev/null | grep -q "$old_label"; then
      echo "  unloading existing $old_label..."
      launchctl unload "$DST_DIR/${old_label}.plist" 2>/dev/null || true
    fi
  done

  # Render: substitute __HOME__ / __SCRIPTS_DIR__ / com.user. label
  sed \
    -e "s|__HOME__|$HOME|g" \
    -e "s|__SCRIPTS_DIR__|$SCRIPTS_DIR|g" \
    -e "s|com\.user\.|com.${LABEL_USER}.|g" \
    "$tpl" > "$dst"

  if ! plutil -lint "$dst" >/dev/null; then
    echo "  ❌ plutil lint failed, removing"
    rm -f "$dst"
    continue
  fi

  launchctl load "$dst"
  echo "  loaded ✓"
done

echo ""
echo "Active daily-flow agents:"
launchctl list | grep "daily-flow" || echo "  (none loaded)"

echo ""
echo "Logs land in: $HOME/Library/Logs/daily-flow/"
echo "To uninstall: launchctl unload \$HOME/Library/LaunchAgents/com.${LABEL_USER}.daily-flow.*.plist && rm \$HOME/Library/LaunchAgents/com.${LABEL_USER}.daily-flow.*.plist"
