# Agent Daily Flow

一套給 Claude Code agent 跑的「開機 / 跨裝置 / 收工」流程規範。

設計給 **TM 內部設計師** —— 假設你有 `~/dotclaude/` 設定 repo、Microsoft 365 帳號（MS Graph token）。所有跨裝置同步都走 git，不依賴任何外部同步工具。

## 這包解決什麼

1. **開機（Session Start）**——讓 agent 自動把昨天進度、跨裝置 ledger、行事曆、Email、Teams 整成一份儀表板，省去你每天早上「想想昨天做到哪」
2. **跨裝置同步**——用一支 git repo（`dotclaude`）+ 一份 ledger 檔，讓 A/B/C 多台機器接力工作不掉資料
3. **收工（Session Handoff）**——commit + push + 寫 daily summary + 標 WIP 狀態，確保隔天/換裝置開工 context 不斷

## 概念架構

### 一張圖看懂整個系統

```
                      ┌─────────────┐
                      │   GitHub    │  ← 唯一的真實來源
                      │  (remote)   │
                      └──┬──┬──┬────┘
                         │  │  │
              ┌──────────┘  │  └──────────┐
              ↓             ↓             ↓
         ┌────────┐    ┌────────┐    ┌────────┐
         │  A 機  │    │  B 機  │    │  C 機  │
         └────────┘    └────────┘    └────────┘

         每台機器都是「對等節點」，沒有主從，
         只透過 GitHub 同步——所有 .git/ 都在本機路徑
```

### 為什麼這樣設計

**核心問題**：設計師常常一天換 2-3 個位置（座位、會議室、家），希望「換台機器接著做」不要斷。

**解法**：用 **git 本身**當同步機制。`.git/` 一律放本機路徑，跨裝置只透過 GitHub remote 同步——可預期、可審計、不掉資料。

### 三層架構

#### 第 1 層：Claude Code 設定（`dotclaude`）

**問題**：我裝在 A 機的 skill / hook / CLAUDE.md，B 機沒有 → 同個 trigger 行為不一致。

**做法**：
- 開一個 private repo `dotclaude`，把 `~/.claude/` 該同步的檔案放進去
- 用 symlink 接回 `~/.claude/`，所以 Claude Code 還是讀原路徑
- 跨裝置只要 `cd ~/dotclaude && git pull` 就同步好

```
~/.claude/CLAUDE.md     →  symlink → ~/dotclaude/CLAUDE.md
~/.claude/skills/       →  symlink → ~/dotclaude/skills/
~/.claude/hooks/        →  symlink → ~/dotclaude/hooks/
```

**新裝置 bootstrap 三步**：

```bash
git clone https://github.com/<my-account>/dotclaude.git ~/dotclaude
bash ~/dotclaude/scripts/bootstrap-symlinks.sh   # 建 symlinks
bash ~/dotclaude/scripts/bootstrap-tools.sh      # brew 裝 gh/direnv/...
```

#### 第 2 層：工作目錄（每個專案各自 push）

每個專案各自有 GitHub remote，正常 git push / pull。沒有特別魔法。

唯一的 convention：**工作目錄放本機路徑**（建議 `~/projects/` 或 `~/work/`）。

#### 第 3 層：跨裝置交接記錄（`ledger`）

**問題**：某台裝置發現「這件事要去另一台才能做」（例：那台才裝那個工具、那台才有那份檔案），怎麼讓另一台開工時自動看到？

**做法**：開一個 ledger 檔，放在 agent 的 memory 目錄。開工流程自動讀。

ledger 三段結構（完整範本在 `templates/cross-device-ledger.md`）：

```markdown
## 🔴 Pending — 任一裝置開工時請處理
- YYYY-MM-DD <發源裝置> → 指派 <目標裝置>：<要做的事>
  - 背景：<為什麼這件事卡在跨裝置>
  - 目標裝置動作：<具體指令>
  - 完成後：搬到 Done 段

## 🆕 新專案啟動 — 另一台可能需要 clone
- YYYY-MM-DD <裝置>：開了 <repo-name>
  - Remote: <gh-account>/<repo> (private/public)
  - 另一台 catch-up：cd <work-dir> && gh repo clone ...
  - 狀態：⏳ 等另一台 clone

## ✅ Done
（完成的搬下來，不刪、留歷史）
```

### 日常節奏

#### 早上開工

說「開始工作」→ agent 自動：

1. 校時 + 問候
2. **讀 ledger Pending 段** → 浮到儀表板 PRIORITY
3. **讀 ledger 新專案啟動段** → 找「不是本機開的」項目 → 提醒 clone
4. 讀 daily summary（昨天做到哪）
5. 跑 sync health check
6. 抓 Calendar / Email / Teams
7. 出儀表板

#### 工作中（最容易踩的坑）

**memory 寫完要 git commit + push**，不要等收工。

memory 是檔案——`MEMORY.md` 索引 + 一堆 `<topic>.md` 明細。**沒 git-add 就不存在於 dotclaude**。換裝置 pull 完只剩索引、明細整批消失。

#### 收工

說「準備收工」→ agent 自動：

1. sync health check（掃所有 repo 看有沒有未 push）
2. commit + push（含 memory）
3. 寫 daily summary 到 `daily-summaries/YYYY-MM-DD.md`
4. 更新 MEMORY 的 Projects 段（last commit + 狀態 + 下一步）
5. 更新 ledger（如果有新專案或跨裝置任務）

### 三個核心檔（要記住）

| 檔案 | 路徑 | 角色 |
|---|---|---|
| `dotclaude` repo | `~/dotclaude/` | Agent 大腦同步（設定 / skill / hook） |
| `ledger` | `~/.claude/projects/<encoded>/memory/cross-device-sync.md` | 跨裝置任務交接區 |
| `daily-summaries/` | `<work-dir>/daily-summaries/YYYY-MM-DD.md` | 「昨天的我」寫給「今天的我」 |

### 三句話帶走

1. **GitHub 是唯一 source of truth**，`.git/` 一律放本機路徑
2. **設定走 `dotclaude` repo + symlink**，每台機器三步 bootstrap
3. **跨裝置任務寫進 ledger**，開工流程會自動讀進儀表板

## 可執行化（scripts / hooks / launchd）

上面的流程是規範。要讓 agent 不用每次 read 三個檔再 grep，這個 repo 同時提供：

- **3 個 Claude Code hooks**（`hooks/`）—— 自動偵測「開工」keyword、`gh repo create`、`git add -A`
- **5 個 bash scripts**（`scripts/`）—— agent 一個 call 拿 JSON（time-budget / today-touched / priority-extract / wip-detector / ledger-lint），省 token
- **4 個 launchd cron**（`LaunchAgents/`）—— msgraph 補水 / 平日傍晚收工提醒 / 週日 ledger 衛生掃 / 每日 dotclaude drift，用 macOS osascript banner

### 前置需求

- macOS（launchd 用的；其他系統用 cron）
- `bash`, `jq`, `python3`, `git`, `gh` 在 PATH
- Claude Code 已裝 + `~/.claude/settings.json` 存在
- （選用）MS Graph token 設在 `~/.env.msgraph` — 給 `msgraph-refresh` 用

### 安裝（依序三步）

#### 1. clone 到固定位置

```bash
cd ~/projects  # 或你的 work dir
gh repo clone JiaWen-Shen/agent-daily-flow
```

#### 2. 註冊 hooks 進 settings.json

打開 `settings-hooks-snippet.json`，把 3 個 hook entries merge 進你的 `~/.claude/settings.json` 的 `hooks` section（**append，不要覆蓋**）。把 `<REPLACE-WITH-PATH-TO>` 換成 repo 的絕對路徑。

最簡單做法：跟 agent 說

```
請把 settings-hooks-snippet.json 的 3 個 hook entries merge 進
~/.claude/settings.json 的 hooks section：
- append 不覆蓋
- 把 <REPLACE-WITH-PATH-TO> 換成這個 repo 的 pwd
- merge 完用 python3 -m json.tool 驗證 JSON
```

#### 3. 安裝 launchd cron

```bash
bash scripts/cron/install-launchd.sh
```

腳本會：用 `sed` 把 plist 模板的 `__HOME__` / `__SCRIPTS_DIR__` / `com.user.` 換成你的實際值；安裝到 `~/Library/LaunchAgents/` 並 `launchctl load`。

### 各部分的觸發條件

| Hook | 觸發 | 行為 |
|---|---|---|
| `daily-flow-inject.sh` | prompt 含「開始工作 / 開工 / 早安 / briefing」 | 注入 time-budget + ledger Pending/🆕 + today-touched + WIP candidates |
| `gh-repo-create-ledger.sh` | `gh repo create <account>/<repo>` Bash 指令 | 自動插 ledger 草稿 entry，agent 補類型/用途 |
| `git-add-all-warn.sh` | `git add -A` / `.` / `--all` | 警示（不 block）—— 建議改明確指定檔案 |

| Cron | 排程 | 行為 |
|---|---|---|
| `msgraph-refresh` | 每 50 分鐘 | 跑 preflight.sh silent refresh；失敗才 banner |
| `work-reminder` | 平日 17:00 | 掃 repo dirty/unpushed，有東西才 banner |
| `ledger-lint` | 週日 09:00 | 掃 stale Pending / malformed，有東西才 banner |
| `dotclaude-drift` | 每日 08:00 | `cd ~/dotclaude && git fetch`，落後就 banner |

### 不用 dotclaude 的人

`dotclaude-drift.sh` 假設你有 `~/dotclaude/` git repo。沒有的話卸這一個 agent：

```bash
launchctl unload ~/Library/LaunchAgents/com.<user>.daily-flow.dotclaude-drift.plist
rm ~/Library/LaunchAgents/com.<user>.daily-flow.dotclaude-drift.plist
```

其他 3 個 cron 跟 dotclaude 無關，照常運作。

### 卸載

```bash
for f in ~/Library/LaunchAgents/com.*.daily-flow.*.plist; do
  launchctl unload "$f"
  rm "$f"
done
# 再從 settings.json 移掉 3 個 hook entries（手動編輯）
```

### 設計筆記

- **為什麼用 launchd 不用 crontab**：macOS 推薦、睡眠醒來會補跑、有 stdout/stderr log
- **為什麼用 UserPromptSubmit 不用 SessionStart hook**：SessionStart 每對話都跑，token 燒不必要；UserPromptSubmit + keyword 只在用戶說「開工」才跑
- **為什麼 hook 寫成 `printf '{}\n'; exit 0`**：fail-closed 防 hook 壞掉時 block 整個 session
- **為什麼 ledger 用 markdown 不用 JSON**：要手動編輯，markdown 友善

## 怎麼分享給同事的 agent

把下面這段貼給對方，他的 Claude Code 會自動 fetch 並整合進既有流程：

```
請去抓 https://github.com/JiaWen-Shen/agent-daily-flow
讀完所有 .md 檔，然後幫我把這套流程整合到我現有的設定裡。

整合規則：
- 可將此流程整合到原有流程裡，不要直接覆蓋
- 整合時自動檢查重複或衝突的規則 / trigger / 路徑，逐項列出來給我確認
- 衝突項目：列出「我目前的版本 vs 這份的版本」，讓我選擇保留哪邊
- 重複項目（兩邊一致）：合併、不重寫

Trigger 對應：
- 我說「開始工作」時跑 start-of-day.md
- 我說「準備收工」時跑 end-of-day.md
- 新增專案、換裝置時讀 cross-device-sync.md
```

或者直接 `gh repo clone JiaWen-Shen/agent-daily-flow` 後把內容抄到自己的工作目錄。

> ⚠️ 這是 private repo（在 the enterprise org `JiaWen-Shen` 底下）——同事必須先 `gh auth login` 到工作帳號才能 clone。

## 整合到既有流程（給 agent 的規則）

如果同事的 Claude Code 已經有自己的開機 / 收工 / 跨裝置流程，**agent 在整合本 repo 時應遵守**：

1. **不覆蓋既有規則**——讀完本 repo 的 `.md` 檔後，先掃用戶的 `~/.claude/CLAUDE.md` 與 memory，找出對應段落（session triggers、auto-commit 規則、device 設定）
2. **自動比對衝突**——對每個重疊主題列出「現有 vs 本 repo」兩邊內容，呈現給用戶選擇
3. **合併、不重寫**——重複（兩邊一致）的規則直接保留，不寫第二次
4. **保留個人設定**——用戶現有的裝置名、專案名、manager / team 等個人化資訊一律保留，本 repo 只補通用規範
5. **整合完輸出 diff**——讓用戶看到「新增了什麼 / 修改了什麼 / 衝突待決」三類項目

整合衝突的決議結果，agent 應寫進用戶的 `~/.claude/CLAUDE.md` 或 memory，**不要寫回本 repo**（本 repo 是 read-only reference）。

## Repo 結構

```
agent-daily-flow/
├── start-of-day.md                   # 開機流程規範
├── end-of-day.md                     # 收工流程規範
├── cross-device-sync.md              # 跨裝置交接規範
├── templates/
│   ├── daily-summary.md              # 當日摘要起手檔
│   ├── cross-device-ledger.md        # ledger 起手檔
│   └── MEMORY.md                     # agent 跨對話記憶骨架
├── scripts/                          # ← 可執行 helpers (agent 直接 call)
│   ├── time-budget.sh
│   ├── today-touched.sh
│   ├── priority-extract.sh
│   ├── wip-detector.sh
│   ├── ledger-lint.sh
│   └── cron/                         # ← launchd 用的 action scripts
│       ├── notify-osa.sh
│       ├── msgraph-refresh.sh
│       ├── work-reminder.sh
│       ├── ledger-lint-notify.sh
│       ├── dotclaude-drift.sh
│       └── install-launchd.sh
├── hooks/                            # ← Claude Code event hooks
│   ├── daily-flow-inject.sh
│   ├── gh-repo-create-ledger.sh
│   └── git-add-all-warn.sh
├── LaunchAgents/                     # ← plist 模板（含佔位符）
│   └── com.user.daily-flow.*.plist
└── settings-hooks-snippet.json       # ← 給 settings.json merge 的 JSON
```

## 前置設定（一次性）

1. **設定 working directory**——選一個固定本機路徑放專案（建議 `~/projects/` 或 `~/work/`）
2. **建 `dotclaude` repo**——把你的 `~/.claude/` 設定（CLAUDE.md / skills / hooks）放進 git，跨裝置用 git pull 同步
3. **建 ledger 檔**——複製 `templates/cross-device-ledger.md` 到你的 memory 目錄（通常 `~/.claude/projects/<encoded-path>/memory/cross-device-sync.md`）
4. **MS Graph token**——morning-briefing 會自動抓 Calendar / Email / Teams，需要 token 設在 `~/.env.msgraph`（公司內部 SSO 取得方式問 IT）
5. **改 CLAUDE.md**——在你的 `~/.claude/CLAUDE.md` 加幾行 trigger，告訴 agent 看到「開始工作」「準備收工」要讀本目錄哪份檔

## CLAUDE.md trigger 範本

```markdown
## Session Triggers

- 「開始工作」/「開工」/「早安」/「briefing」→ 讀 `<path>/agent-daily-flow/start-of-day.md` 並執行
- 「準備收工」→ 讀 `<path>/agent-daily-flow/end-of-day.md` 並執行
- 「開新專案」→ 讀 `<path>/agent-daily-flow/cross-device-sync.md` 的「新專案 flow」段
- 「換裝置」/「切到這台」→ 讀 `<path>/agent-daily-flow/cross-device-sync.md` 的「device-sync 流程」段
```

## 設計原則

- **Agent 視角的可執行性 > 文檔可讀性**——所有指令都假設 agent 會直接照跑，所以指令明確、bash block 完整、容錯處理寫死
- **Time Budget 校時為基準**——所有時間顯示都從一次 curl 抓的 HTTP date header 推算，禁止 agent 自己心算 UTC→local
- **敘事節奏（Narration cadence）**——5–15 秒的 tool call 等待時間用敘事填補，避免「系統卡住了嗎」焦慮
- **狀態 taxonomy 統一**——所有專案進度只有 `🟢 進行中 / 🚧 卡關 / 🅿️ 擱置 / ✅ 結案`
