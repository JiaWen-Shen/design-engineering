#!/bin/bash
# AI 環境體檢 script — 2026-07
# 獨立可攜檔案：任何裝置都能跑，不需要先 clone team-ai-ops，不需要 gh／git 設定。
# 雙擊這個檔案就會開 Terminal 執行，不用打指令、不用帶參數。
# 報告存在受訪者自己的桌面，跑完請把這份檔案（AirDrop／Slack 皆可）傳給幫忙體檢的 squad member，
# squad member 收到後用同資料夾的 submit-report.sh 收進 repo、開 PR。

set -uo pipefail

PERSON="$(whoami)"
DEVICE="$(hostname -s 2>/dev/null || hostname)"
DATE="$(date +%Y-%m-%d)"
OUT_FILE="$HOME/Desktop/ai-env-healthcheck-${PERSON}-${DATE}.md"

PASS=0
FAIL=0
INFO=0
REPORT=""

add() { REPORT="${REPORT}
$1"; }

check() {
  local label="$1" status="$2" detail="$3"
  case "$status" in
    pass) PASS=$((PASS+1)); add "- ✅ **${label}** — ${detail}" ;;
    fail) FAIL=$((FAIL+1)); add "- ❌ **${label}** — ${detail}" ;;
    *)    INFO=$((INFO+1)); add "- ℹ️ **${label}** — ${detail}" ;;
  esac
}

add "# AI 環境體檢 — ${PERSON}"
add "日期：${DATE}　裝置：${DEVICE}"
add ""
add "## Script 檢測"

# 1. Claude Code 安裝版本
CLI_VER="$(claude --version 2>/dev/null || echo '')"
if [ -n "$CLI_VER" ]; then
  check "Claude Code CLI 版本" "info" "$CLI_VER"
else
  check "Claude Code CLI 版本" "info" "未偵測到 CLI（可能只用 VSCode extension 或桌面版）"
fi

if command -v code >/dev/null 2>&1; then
  VSCODE_EXT="$(code --list-extensions --show-versions 2>/dev/null | grep -i claude || echo '')"
  [ -n "$VSCODE_EXT" ] && check "VSCode Claude extension" "info" "$VSCODE_EXT"
fi

if [ -d "/Applications/Claude.app" ]; then
  DESKTOP_VER="$(defaults read /Applications/Claude.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo '')"
  [ -n "$DESKTOP_VER" ] && check "Claude 桌面版" "info" "v${DESKTOP_VER}"
fi

# 3. 外掛 & MCP
# Plugin 安裝由 Claude Code 自己管理；~/.claude/skills 下的自訂／舊連結是另一個 surface，
# 後面的可攜性檢查不會把 plugin cache 當成那些連結的修復來源。
if command -v claude >/dev/null 2>&1; then
  PLUGIN_LIST="$(claude plugin list 2>/dev/null \
    | grep -E '^  [❯ ]|^    (Scope|Status):' \
    | tr '\n' ' ' \
    | sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//')"
  check "Claude plugins（有效狀態）" "info" "${PLUGIN_LIST:-未偵測到已安裝 plugin}"
elif [ -d "$HOME/.claude/plugins" ]; then
  check "Claude plugins（有效狀態）" "info" "偵測到 plugins 目錄，但無 Claude Code CLI 可查有效狀態"
else
  check "Claude plugins（有效狀態）" "info" "未偵測到"
fi

if [ -f "$HOME/.claude.json" ]; then
  # mcpServers 的 dictionary raw extraction 只輸出 server 名稱；不要 deserialize 可能含 token 的整份檔案。
  MCP_LIST="$(/usr/bin/plutil -extract mcpServers raw "$HOME/.claude.json" 2>/dev/null \
    | tr '\n' ',' | sed 's/,$//')"
  check "MCP servers" "info" "${MCP_LIST:-（無或無法安全讀取）}"
fi

# 4. Skill 盤點（只列 global，project-level 請訪談時問對方常用哪些專案 skill）
if [ -d "$HOME/.claude/skills" ]; then
  SKILL_LIST="$(ls "$HOME/.claude/skills" 2>/dev/null | tr '\n' ',' | sed 's/,$//')"
  check "Global skills" "info" "${SKILL_LIST:-（空）}"
else
  check "Global skills" "info" "無 ~/.claude/skills 目錄"
fi

# 5. CLAUDE.md／MEMORY.md 結構健康度（只看結構，不讀內容）
CLAUDE_MD="$HOME/.claude/CLAUDE.md"
# Read through the runtime path so both absolute and relative symlinks resolve from their own directory.
CLAUDE_MD_REAL="$CLAUDE_MD"
if [ -f "$CLAUDE_MD_REAL" ] && [ -r "$CLAUDE_MD_REAL" ]; then
  LINES="$(wc -l < "$CLAUDE_MD_REAL" | tr -d ' ')"
  MTIME="$(stat -f '%Sm' -t '%Y-%m-%d' "$CLAUDE_MD_REAL" 2>/dev/null || stat -c '%y' "$CLAUDE_MD_REAL" 2>/dev/null | cut -d' ' -f1)"
  STALE="$(find -L "$CLAUDE_MD_REAL" -mtime +90 2>/dev/null)"
  if [ -n "$STALE" ]; then
    check "全域 CLAUDE.md" "fail" "${LINES} 行，最後更新 ${MTIME}（超過 90 天沒動，提醒本人自行整理）"
  else
    check "全域 CLAUDE.md" "pass" "${LINES} 行，最後更新 ${MTIME}"
  fi
else
  check "全域 CLAUDE.md" "fail" "從未建立"
fi

# 注意：~/.claude/projects 常見是 symlink（例如指到 ~/dotclaude/projects）。
# find 預設 -P 模式不跟隨作為起始路徑的 symlink，一定要加 -L，不然永遠找不到東西。
MEMORY_FILES="$(find -L "$HOME/.claude/projects" -maxdepth 4 -iname "MEMORY.md" 2>/dev/null)"
if [ -n "$MEMORY_FILES" ]; then
  check "MEMORY.md" "pass" "找到：$(echo "$MEMORY_FILES" | tr '\n' ',' | sed 's/,$//')"
else
  check "MEMORY.md" "fail" "從未建立"
fi

# 11. 歷史工作路徑（給訪談用的物件證據，不是紅旗判定）
# 用 ${p##*/} 純 bash 參數展開取檔名，不用外部 basename 指令——
# 實測 basename 遇到開頭是 "-" 的檔名（這裡的編碼名稱全部以 "-" 開頭）會被誤判成選項參數而報錯。
# 不試圖把編碼名反解回真實路徑：blind 的 "-" 轉 "/" 取代，遇到資料夾名本身就帶連字號
# 的情況（例如 team-ai-ops）會產生比原始編碼更誤導的結果，原始編碼名讓訪談員肉眼核對就夠。
PROJECT_NAMES=""
while IFS= read -r p; do
  PROJECT_NAMES="${PROJECT_NAMES}${p##*/},"
done < <(find -L "$HOME/.claude/projects" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort)
PROJECT_NAMES="${PROJECT_NAMES%,}"
if [ -n "$PROJECT_NAMES" ]; then
  check "歷史工作路徑（訪談用）" "info" "近期出現過（原始編碼名，訪談員肉眼核對）：${PROJECT_NAMES}"
fi

# 6. Repo containment — project checkout 直接放在 $HOME 會讓 agent 從 repo 往上一層就碰到使用者根目錄，
# 放大相對路徑、向上搜尋與清理命令的 blast radius。排除預期放在家目錄的個人設定 repo。
DOTFILES_EXCLUDE='^(dotclaude|dotfiles|\.dotfiles)$'
LOOSE_REPOS=""
for d in "$HOME"/*/; do
  BASENAME="${d%/}"
  BASENAME="${BASENAME##*/}"
  [[ "$BASENAME" =~ $DOTFILES_EXCLUDE ]] && continue
  [ -d "${d}.git" ] && LOOSE_REPOS="${LOOSE_REPOS}${d}
"
done
if [ -n "$LOOSE_REPOS" ]; then
  check "Repo containment（家目錄直屬）" "fail" "以下 checkout 直接放在家目錄下：$(echo "$LOOSE_REPOS" | tr '\n' ',' | sed 's/,$//')→ 經本人確認後移進 project folder，避免 agent 起始位置緊鄰使用者根目錄"
else
  check "Repo containment（家目錄直屬）" "pass" "沒有 Git checkout 直接放在家目錄下"
fi

# 7+8. 明碼 Secret 掃描（優先度最低，基本 pattern）+ 未推送風險 —— 只查上面找到的 checkout
SECRET_PATTERN='ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,}'
if [ -n "$LOOSE_REPOS" ]; then
  while IFS= read -r d; do
    [ -d "$d" ] || continue
    HITS="$(grep -rEl "$SECRET_PATTERN" "$d" \
      --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=test --exclude-dir=tests \
      --exclude='*.test.*' --exclude='*.spec.*' --exclude='*.jsonl' \
      2>/dev/null | tr '\n' ',' | sed 's/,$//')"
    if [ -n "$HITS" ]; then
      check "Secret 掃描 — ${d}" "info" "疑似明碼 secret：${HITS} → 直接補進 .gitignore"
    fi

    UNPUSHED="$(git -C "$d" log --branches --not --remotes --oneline 2>/dev/null | wc -l | tr -d ' ')"
    REMOTE="$(git -C "$d" remote 2>/dev/null)"
    if [ "${UNPUSHED:-0}" -gt 0 ] && [ -z "$REMOTE" ]; then
      check "未推送風險 — ${d}" "fail" "${UNPUSHED} 個 commit 未推送，且無 remote"
    elif [ "${UNPUSHED:-0}" -gt 0 ]; then
      check "未推送風險 — ${d}" "info" "${UNPUSHED} 個 commit 未推送（有 remote）"
    fi
  done <<< "$LOOSE_REPOS"
fi

# 9. Claude runtime 與可攜性配線是兩個獨立狀態。
# 本機 regular paths 是健康架構；只有偵測到 symlink 時才檢查可攜性配線。
CLAUDE_ROOT="$HOME/.claude"
SETTINGS_PATH="$CLAUDE_ROOT/settings.json"
SETTINGS_VALID=false
if [ -f "$SETTINGS_PATH" ] && [ -r "$SETTINGS_PATH" ] \
  && /usr/bin/plutil -convert json -o /dev/null "$SETTINGS_PATH" 2>/dev/null; then
  SETTINGS_VALID=true
  check "Claude settings runtime" "pass" "settings.json 存在、可讀，且為有效 JSON"
else
  check "Claude settings runtime" "fail" "settings.json 缺少、無法解析或無法讀取"
fi

# 只輸出明確 allowlist 的非敏感 scalar key。plutil 仍須解析 settings.json 才能定位 key，
# 但 collector 不要求、儲存或輸出 credential value，避免 token 進入 shell 變數與報告 surface。
read_safe_setting() {
  local key="$1" type
  [ "$SETTINGS_VALID" = true ] || return
  type="$(/usr/bin/plutil -type "$key" "$SETTINGS_PATH" 2>/dev/null || true)"
  case "$type" in
    string|bool|integer|float)
      /usr/bin/plutil -extract "$key" raw "$SETTINGS_PATH" 2>/dev/null || true
      ;;
  esac
}

PORTABILITY_LINKS=0
PORTABILITY_ISSUES=""
inspect_portability_link() {
  local path="$1" expected="$2" label="$3"
  [ -L "$path" ] || return
  PORTABILITY_LINKS=$((PORTABILITY_LINKS+1))
  if [ ! -e "$path" ]; then
    PORTABILITY_ISSUES="${PORTABILITY_ISSUES}${label} 是斷裂連結；"
    return
  fi
  case "$expected" in
    file)
      [ -f "$path" ] && [ -r "$path" ] \
        || PORTABILITY_ISSUES="${PORTABILITY_ISSUES}${label} 不是可讀檔案；"
      ;;
    directory)
      [ -d "$path" ] && [ -x "$path" ] \
        || PORTABILITY_ISSUES="${PORTABILITY_ISSUES}${label} 不是可用目錄；"
      ;;
    entry)
      { [ -f "$path" ] && [ -r "$path" ]; } || { [ -d "$path" ] && [ -x "$path" ]; } \
        || PORTABILITY_ISSUES="${PORTABILITY_ISSUES}${label} 不是可用檔案或目錄；"
      ;;
  esac
}

for item in CLAUDE.md settings.json; do
  inspect_portability_link "$CLAUDE_ROOT/$item" file "$item"
done
for item in skills hooks commands; do
  path="$CLAUDE_ROOT/$item"
  inspect_portability_link "$path" directory "$item"
  if [ ! -L "$path" ] && [ -d "$path" ]; then
    while IFS= read -r child; do
      inspect_portability_link "$child" entry "$item/${child##*/}"
    done < <(find "$path" -mindepth 1 -maxdepth 1 -type l 2>/dev/null | sort)
  fi
done

if [ -n "$PORTABILITY_ISSUES" ]; then
  check "Claude 設定可攜性配線（可選）" "fail" "$PORTABILITY_ISSUES"
elif [ "$PORTABILITY_LINKS" -gt 0 ]; then
  check "Claude 設定可攜性配線（可選）" "pass" "偵測到 ${PORTABILITY_LINKS} 個連結；全部可解析且對應 runtime path 可用（不代表來源新鮮度或另一台裝置已同步）"
else
  check "Claude 設定可攜性配線（可選）" "not_applicable" "未偵測到 managed path 連結；本機設定可健康使用，是否需要備份或跨裝置攜帶由訪談確認"
fi

# 10. Account type + Prompt Cache + 主要使用 model
# settings.json.env 是有效 runtime 設定面；VENDOR 無 base URL，ENTERPRISE 使用團隊 internal AI gateway endpoint。
# 若 settings 無效，前面的 runtime finding 已 fail；這裡避免把讀取失敗誤判成健康的 VENDOR。
if [ "$SETTINGS_VALID" != true ]; then
  check "Account type" "info" "settings.json 無效，無法安全推斷 ENTERPRISE 或 VENDOR"
  check "Prompt Cache TTL" "info" "settings.json 無效，需先修復 runtime 設定後再判定 cache policy"
else
BASE_URL="$(read_safe_setting env.ANTHROPIC_BASE_URL)"
ENABLE_1H="$(read_safe_setting env.ENABLE_PROMPT_CACHING_1H)"
FORCE_5M="$(read_safe_setting env.FORCE_PROMPT_CACHING_5M)"
ENABLE_1H_PRESENT=false
FORCE_5M_PRESENT=false
[ -n "$(/usr/bin/plutil -type env.ENABLE_PROMPT_CACHING_1H "$SETTINGS_PATH" 2>/dev/null || true)" ] && ENABLE_1H_PRESENT=true
[ -n "$(/usr/bin/plutil -type env.FORCE_PROMPT_CACHING_5M "$SETTINGS_PATH" 2>/dev/null || true)" ] && FORCE_5M_PRESENT=true

if [[ "$BASE_URL" == *"ai-gateway.example.com"* ]]; then
  ACCOUNT_TYPE="ENTERPRISE"
  check "Account type" "pass" "ENTERPRISE（settings.json 使用團隊 internal AI gateway endpoint）"
  if [ "$ENABLE_1H" = "1" ] && [ "$FORCE_5M_PRESENT" = false ]; then
    check "Prompt Cache TTL" "pass" "ENTERPRISE 團隊標準已對齊：ENABLE_PROMPT_CACHING_1H=1，且未設定 FORCE_PROMPT_CACHING_5M"
  else
    check "Prompt Cache TTL" "fail" "ENTERPRISE 必須設定 ENABLE_PROMPT_CACHING_1H=1 並移除 FORCE_PROMPT_CACHING_5M"
  fi
elif [ -z "$BASE_URL" ]; then
  ACCOUNT_TYPE="VENDOR"
  check "Account type" "pass" "VENDOR（settings.json 未覆寫 ANTHROPIC_BASE_URL）"
  if [ "$FORCE_5M_PRESENT" = true ] || { [ "$ENABLE_1H_PRESENT" = true ] && [ "$ENABLE_1H" != "1" ]; }; then
    check "Prompt Cache TTL" "fail" "VENDOR 預設已使用 1hr caching；移除 FORCE_PROMPT_CACHING_5M 與非 1 的 ENABLE_PROMPT_CACHING_1H 覆寫"
  else
    check "Prompt Cache TTL" "pass" "VENDOR 使用平台預設 1hr caching；無衝突的 5 分鐘覆寫"
  fi
else
  ACCOUNT_TYPE="UNKNOWN"
  check "Account type" "info" "偵測到自訂 ANTHROPIC_BASE_URL；無法安全推斷 ENTERPRISE 或 VENDOR，訪談確認"
  check "Prompt Cache TTL" "info" "自訂 endpoint 的 caching policy 未知；不自動判定或修復"
fi
fi

MODEL="$(read_safe_setting model)"
check "主要使用 model" "info" "${MODEL:-未設定（走預設）}"

add ""
add "## 訪談檢測（squad member 另外用 interview-form.md 進行，錄影記錄，不寫在這份報告）"
add ""
add "---"
add "**摘要**：${PASS} pass / ${FAIL} fail / ${INFO} info"

echo "$REPORT" > "$OUT_FILE"
echo "$REPORT"
echo ""
echo "報告已存到桌面：$OUT_FILE"
echo "請把這份檔案傳給幫你做體檢的 squad member（AirDrop／Slack／Teams 皆可）。"
read -rp "按 Enter 關閉視窗..." _
