#!/usr/bin/env bash
# ledger-lint.sh — scan cross-device-sync ledger for stale / malformed entries
# Output: JSON report
# Usage: bash ledger-lint.sh [--stale-days N]
#   env: LEDGER_PATH, STALE_DAYS (default: 14)

set -euo pipefail

if [ -z "${LEDGER_PATH:-}" ]; then
  LEDGER_PATH=$(ls "$HOME"/.claude/projects/*/memory/cross-device-sync.md 2>/dev/null | head -1 || true)
fi
STALE_DAYS="${STALE_DAYS:-14}"

if [ -z "${LEDGER_PATH:-}" ] || [ ! -f "$LEDGER_PATH" ]; then
  printf '{"error": "ledger not found (set LEDGER_PATH env)", "stale": [], "malformed": []}\n'
  exit 0
fi

# Use python for date arithmetic + section parsing — bash date math is awful
LEDGER_PATH="$LEDGER_PATH" STALE_DAYS="$STALE_DAYS" python3 - <<'PY'
import os, re, sys, json
from datetime import date, timedelta

path = os.environ['LEDGER_PATH']
stale_days = int(os.environ['STALE_DAYS'])
today = date.today()
threshold = today - timedelta(days=stale_days)

with open(path) as f:
    content = f.read()

# Split into sections by H2
sections = {}
current = None
for line in content.splitlines():
    m = re.match(r'^## (.+)$', line)
    if m:
        current = m.group(1).strip()
        sections[current] = []
    elif current:
        sections[current].append(line)

def parse_entries(lines):
    """Yield (date_str, header_line) for each top-level bullet entry"""
    for line in lines:
        m = re.match(r'^- \*\*(\d{4}-\d{2}-\d{2})\b', line)
        if m:
            yield m.group(1), line

# Stale Pending: any entry in 🔴 Pending older than threshold
stale = []
pending_section = next((v for k, v in sections.items() if 'Pending' in k), [])
for d, header in parse_entries(pending_section):
    try:
        entry_date = date.fromisoformat(d)
        if entry_date < threshold:
            age = (today - entry_date).days
            stale.append({'date': d, 'age_days': age, 'header': header[:160]})
    except ValueError:
        pass

# Stale 新專案啟動: entries with ⏳ status older than threshold
new_section = next((v for k, v in sections.items() if '新專案啟動' in k), [])
stale_new = []
# Group lines by entry (each entry starts with "- **")
entry_blocks = []
current_block = []
for line in new_section:
    if re.match(r'^- \*\*\d{4}-\d{2}-\d{2}', line):
        if current_block:
            entry_blocks.append(current_block)
        current_block = [line]
    elif current_block:
        current_block.append(line)
if current_block:
    entry_blocks.append(current_block)

for block in entry_blocks:
    header = block[0]
    m = re.match(r'^- \*\*(\d{4}-\d{2}-\d{2})', header)
    if not m:
        continue
    d = m.group(1)
    body = '\n'.join(block)
    if '⏳' not in body:
        continue  # done/✅ entries are fine
    try:
        entry_date = date.fromisoformat(d)
        if entry_date < threshold:
            age = (today - entry_date).days
            stale_new.append({'date': d, 'age_days': age, 'header': header[:160]})
    except ValueError:
        pass

# Malformed: top-level Pending entries missing required fields
required_fields = ['背景', '動作']  # at least one of these patterns
malformed = []
current_block = []
entry_blocks = []
for line in pending_section:
    if re.match(r'^- \*\*\d{4}-\d{2}-\d{2}', line):
        if current_block:
            entry_blocks.append(current_block)
        current_block = [line]
    elif current_block:
        current_block.append(line)
if current_block:
    entry_blocks.append(current_block)

for block in entry_blocks:
    body = '\n'.join(block)
    missing = [f for f in required_fields if f not in body]
    if missing:
        malformed.append({'header': block[0][:160], 'missing_fields': missing})

print(json.dumps({
    'ledger_path': path,
    'today': str(today),
    'stale_days_threshold': stale_days,
    'stale_pending': stale,
    'stale_pending_clone': stale_new,
    'malformed_pending': malformed,
    'summary': {
        'stale_pending_count': len(stale),
        'stale_pending_clone_count': len(stale_new),
        'malformed_count': len(malformed),
    }
}, ensure_ascii=False, indent=2))
PY
