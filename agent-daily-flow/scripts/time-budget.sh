#!/usr/bin/env bash
# time-budget.sh — single source of truth for current time
# Output: JSON to stdout
# Usage: bash time-budget.sh

set -euo pipefail

UTC_RAW=$(curl -s --max-time 5 -I https://www.google.com 2>/dev/null | grep -i "^date:" | head -1 | sed 's/^[Dd]ate: //I' | tr -d '\r' || true)
[ -z "${UTC_RAW:-}" ] && UTC_RAW=$(curl -s --max-time 5 -I https://www.cloudflare.com 2>/dev/null | grep -i "^date:" | head -1 | sed 's/^[Dd]ate: //I' | tr -d '\r' || true)
[ -z "${UTC_RAW:-}" ] && UTC_RAW=$(curl -s --max-time 5 -I https://www.apple.com 2>/dev/null | grep -i "^date:" | head -1 | sed 's/^[Dd]ate: //I' | tr -d '\r' || true)

if [ -z "${UTC_RAW:-}" ]; then
  printf '{"calibrated": false, "error": "all curl endpoints failed"}\n'
  exit 0
fi

if date --version >/dev/null 2>&1; then
  EPOCH=$(date -u -d "$UTC_RAW" +%s)
else
  EPOCH=$(TZ=UTC date -jf '%a, %d %b %Y %H:%M:%S GMT' "$UTC_RAW" +%s)
fi

export TZ="Asia/Taipei"
fmt() { date -r "$EPOCH" "$1" 2>/dev/null || date -d "@$EPOCH" "$1"; }

UTC_NOW=$(TZ=UTC fmt '+%Y-%m-%dT%H:%M:%SZ')
LOCAL_NOW=$(fmt '+%Y-%m-%d %H:%M %a')
LOCAL_HOUR=$(fmt '+%H')
LOCAL_TODAY=$(fmt '+%Y-%m-%d')
TZ_OFFSET=$(fmt '+%z')

# Greeting band
if [ "$LOCAL_HOUR" -ge 5 ] && [ "$LOCAL_HOUR" -le 10 ]; then
  BAND="morning"
elif [ "$LOCAL_HOUR" -ge 11 ] && [ "$LOCAL_HOUR" -le 16 ]; then
  BAND="afternoon"
else
  BAND="evening"
fi

jq -n \
  --arg utc "$UTC_NOW" \
  --arg local "$LOCAL_NOW" \
  --arg hour "$LOCAL_HOUR" \
  --arg today "$LOCAL_TODAY" \
  --arg tz "$TZ_OFFSET" \
  --arg band "$BAND" \
  '{calibrated: true, utc_now: $utc, local_now: $local, local_hour: ($hour | tonumber), local_today: $today, tz_offset: $tz, greeting_band: $band}'
