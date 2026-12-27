#!/usr/bin/env bash
# notify-osa.sh — wrapper around `osascript display notification`
# Usage: notify-osa.sh <title> <subtitle> <body>

set -euo pipefail

TITLE="${1:-Notification}"
SUBTITLE="${2:-}"
BODY="${3:-}"

# Escape double quotes for AppleScript
escape() { echo "$1" | sed 's/"/\\"/g'; }

T=$(escape "$TITLE")
S=$(escape "$SUBTITLE")
B=$(escape "$BODY")

if [ -n "$S" ]; then
  osascript -e "display notification \"$B\" with title \"$T\" subtitle \"$S\""
else
  osascript -e "display notification \"$B\" with title \"$T\""
fi
