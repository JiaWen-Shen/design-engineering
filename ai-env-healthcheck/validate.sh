#!/bin/bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
MACOS_COLLECTOR="$HERE/healthcheck.command"
MACOS_REGRESSION="$HERE/tests/macos-healthcheck-regression.sh"
WINDOWS_REGRESSION="$HERE/tests/windows-healthcheck-regression.ps1"

pass() { printf 'PASS: %s\n' "$1"; }
skip() { printf 'SKIP: %s\n' "$1"; }

bash -n "$MACOS_COLLECTOR"
bash -n "$MACOS_REGRESSION"
pass "shell syntax"

for script in \
  "$HERE/healthcheck-windows.ps1" \
  "$HERE/remediate-healthcheck-windows.ps1" \
  "$WINDOWS_REGRESSION"; do
  bytes="$(LC_ALL=C od -An -tx1 -N3 "$script" | tr -d ' \n')"
  if [ "$bytes" != "efbbbf" ]; then
    printf 'FAIL: UTF-8 BOM missing: %s\n' "$script" >&2
    exit 1
  fi
done
pass "PowerShell UTF-8 BOM"

bash "$MACOS_REGRESSION"

if command -v pwsh >/dev/null 2>&1; then
  pwsh -NoProfile -File "$WINDOWS_REGRESSION"
  if pwsh -NoProfile -Command 'if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { exit 0 } else { exit 1 }'; then
    pass "Windows regression (native PowerShell 7 host)"
  else
    pass "Windows regression (non-Windows PowerShell 7 host)"
    skip "native Windows proof; use the path-scoped Windows health-check CI workflow"
  fi
else
  skip "Windows regression; pwsh is unavailable"
  skip "native Windows proof; use the path-scoped Windows health-check CI workflow"
fi

git -C "$ROOT" diff --check
pass "git diff --check"

printf '\nValidation complete. The Windows regression owns account-aware cache policy, safe projection, redaction, read-only preview, verified remediation, BOM, and unknown-endpoint refusal assertions.\n'
