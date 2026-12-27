#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COLLECTOR="$ROOT/healthcheck.command"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

prepare_home() {
  local home="$1"
  mkdir -p "$home/Desktop" "$home/.claude/projects"
  printf '# fixture\n' > "$home/.claude/CLAUDE.md"
  printf '{}\n' > "$home/.claude/settings.json"
}

capture_fixture() {
  local name="$1" home
  home="$TMP/$name"
  printf '\n' | HOME="$home" /bin/bash "$COLLECTOR"
}

run_fixture() {
  local name="$1" expected="$2" output
  output="$(capture_fixture "$name")"
  if ! grep -Fq "$expected" <<< "$output"; then
    printf 'FAIL %s: expected %s\n%s\n' "$name" "$expected" "$output" >&2
    return 1
  fi
  printf 'PASS %s\n' "$name"
}

reject_fixture() {
  local name="$1" rejected="$2" output
  output="$(capture_fixture "$name")"
  if grep -Fq "$rejected" <<< "$output"; then
    printf 'FAIL %s: rejected output %s\n%s\n' "$name" "$rejected" "$output" >&2
    return 1
  fi
  printf 'PASS %s rejects sensitive/misclassified output\n' "$name"
}

local_home="$TMP/local-only"
prepare_home "$local_home"
mkdir -p "$local_home/.claude/skills/local" "$local_home/.claude/hooks"
run_fixture local-only 'ℹ️ **Claude 設定可攜性配線（可選）** — 未偵測到 managed path 連結'

absent_home="$TMP/absent-optional"
prepare_home "$absent_home"
run_fixture absent-optional '✅ **Claude settings runtime**'
run_fixture absent-optional '未偵測到 managed path 連結'

linked_home="$TMP/top-level-links"
linked_target="$linked_home/source"
mkdir -p "$linked_home/.claude" "$linked_home/Desktop" "$linked_home/.claude/projects" "$linked_target/skills" "$linked_target/hooks"
printf '# linked\n' > "$linked_target/CLAUDE.md"
printf '{}\n' > "$linked_target/settings.json"
for item in CLAUDE.md settings.json skills hooks; do ln -s "$linked_target/$item" "$linked_home/.claude/$item"; done
run_fixture top-level-links '✅ **Claude 設定可攜性配線（可選）** — 偵測到 4 個連結'

mixed_home="$TMP/mixed"
prepare_home "$mixed_home"
mkdir -p "$mixed_home/.claude/skills/local" "$mixed_home/.claude/hooks" "$mixed_home/.claude/commands/local" "$mixed_home/non-git/shared-skill" "$mixed_home/non-git/shared-hook"
ln -s "$mixed_home/non-git/shared-skill" "$mixed_home/.claude/skills/shared"
ln -s "$mixed_home/non-git/shared-hook" "$mixed_home/.claude/hooks/shared"
printf '# local command\n' > "$mixed_home/.claude/commands/local/local.md"
run_fixture mixed '✅ **Claude 設定可攜性配線（可選）** — 偵測到 2 個連結'

dangling_required="$TMP/dangling-required"
mkdir -p "$dangling_required/.claude" "$dangling_required/Desktop" "$dangling_required/.claude/projects"
ln -s "$dangling_required/missing/CLAUDE.md" "$dangling_required/.claude/CLAUDE.md"
printf '{}\n' > "$dangling_required/.claude/settings.json"
run_fixture dangling-required '❌ **全域 CLAUDE.md**'
run_fixture dangling-required '❌ **Claude 設定可攜性配線（可選）** — CLAUDE.md 是斷裂連結'

dangling_child="$TMP/dangling-child"
prepare_home "$dangling_child"
mkdir -p "$dangling_child/.claude/skills/local" "$dangling_child/.claude/hooks"
ln -s "$dangling_child/missing-skill" "$dangling_child/.claude/skills/shared"
run_fixture dangling-child '❌ **Claude 設定可攜性配線（可選）** — skills/shared 是斷裂連結'

dangling_commands="$TMP/dangling-commands"
prepare_home "$dangling_commands"
ln -s "$dangling_commands/missing-commands" "$dangling_commands/.claude/commands"
run_fixture dangling-commands '❌ **Claude 設定可攜性配線（可選）** — commands 是斷裂連結'

commands_mix="$TMP/commands-mix"
prepare_home "$commands_mix"
mkdir -p "$commands_mix/.claude/commands/local" "$commands_mix/non-git/shared-command"
printf '# command\n' > "$commands_mix/.claude/commands/local/local.md"
ln -s "$commands_mix/non-git/shared-command" "$commands_mix/.claude/commands/shared"
run_fixture commands-mix '✅ **Claude 設定可攜性配線（可選）** — 偵測到 1 個連結'

invalid_settings="$TMP/invalid-settings"
prepare_home "$invalid_settings"
printf '{ invalid\n' > "$invalid_settings/.claude/settings.json"
run_fixture invalid-settings '❌ **Claude settings runtime**'
run_fixture invalid-settings '未偵測到 managed path 連結'

loose_repo="$TMP/loose-repo"
prepare_home "$loose_repo"
mkdir -p "$loose_repo/vendor-checkout/.git" "$loose_repo/second-checkout/.git"
run_fixture loose-repo '❌ **Repo containment（家目錄直屬）** — 以下 checkout 直接放在家目錄下：'
run_fixture loose-repo "$loose_repo/vendor-checkout/"
run_fixture loose-repo "$loose_repo/second-checkout/"

contained_repo="$TMP/contained-repo"
prepare_home "$contained_repo"
mkdir -p "$contained_repo/projects/nested-checkout/.git"
run_fixture contained-repo '✅ **Repo containment（家目錄直屬）** — 沒有 Git checkout 直接放在家目錄下'

enterprise_ok="$TMP/enterprise-ok"
prepare_home "$enterprise_ok"
cat > "$enterprise_ok/.claude/settings.json" <<'JSON'
{"env":{"ANTHROPIC_BASE_URL":"https://api.ai-gateway.example.com/prod/aiendpoint/","ANTHROPIC_AUTH_TOKEN":"fixture-token-must-never-appear","ENABLE_PROMPT_CACHING_1H":"1"},"model":"enterprise-auto"}
JSON
run_fixture enterprise-ok '✅ **Account type** — ENTERPRISE'
run_fixture enterprise-ok '✅ **Prompt Cache TTL** — ENTERPRISE 團隊標準已對齊'
reject_fixture enterprise-ok 'fixture-token-must-never-appear'

enterprise_bad="$TMP/enterprise-bad"
prepare_home "$enterprise_bad"
cat > "$enterprise_bad/.claude/settings.json" <<'JSON'
{"env":{"ANTHROPIC_BASE_URL":"https://api.ai-gateway.example.com/prod/aiendpoint/","FORCE_PROMPT_CACHING_5M":"1"}}
JSON
run_fixture enterprise-bad '❌ **Prompt Cache TTL** — ENTERPRISE 必須設定 ENABLE_PROMPT_CACHING_1H=1'

vendor_default="$TMP/vendor-default"
prepare_home "$vendor_default"
run_fixture vendor-default '✅ **Account type** — VENDOR'
run_fixture vendor-default '✅ **Prompt Cache TTL** — VENDOR 使用平台預設 1hr caching'

vendor_explicit_one="$TMP/vendor-explicit-one"
prepare_home "$vendor_explicit_one"
printf '{"env":{"ENABLE_PROMPT_CACHING_1H":"1"}}\n' > "$vendor_explicit_one/.claude/settings.json"
run_fixture vendor-explicit-one '✅ **Prompt Cache TTL** — VENDOR 使用平台預設 1hr caching'

vendor_bad="$TMP/vendor-bad"
prepare_home "$vendor_bad"
printf '{"env":{"ENABLE_PROMPT_CACHING_1H":"0","FORCE_PROMPT_CACHING_5M":"1"}}\n' > "$vendor_bad/.claude/settings.json"
run_fixture vendor-bad '❌ **Prompt Cache TTL** — VENDOR 預設已使用 1hr caching'

custom_endpoint="$TMP/custom-endpoint"
prepare_home "$custom_endpoint"
printf '{"env":{"ANTHROPIC_BASE_URL":"https://proxy.example.test"}}\n' > "$custom_endpoint/.claude/settings.json"
run_fixture custom-endpoint 'ℹ️ **Account type** — 偵測到自訂 ANTHROPIC_BASE_URL'
run_fixture custom-endpoint 'ℹ️ **Prompt Cache TTL** — 自訂 endpoint 的 caching policy 未知'

printf 'PASS: corrected macOS account-aware cache policy and token-safe settings reads\n'
