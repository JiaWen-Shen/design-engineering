# End of Day（收工流程）

用戶說「收工」／「準備收工」時觸發此流程；「整理一下」／「切任務」／「checkpoint」走 mid-day checkpoint。兩者先使用 `~/dotclaude/scripts/handoff-flow.sh` 做 remote-first preflight：能安全 fast-forward 才先 pull，dirty／diverged／unpushed 時停下詢問。

## 核心理念

收工的目的是**讓隔天 / 換裝置開工時，context 不會斷**。所以：
- 該 push 的都 push
- WIP 狀態清楚標出來
- 寫一份「人和 agent 都看得懂」的當日 summary
- 更新 MEMORY 的 Projects 狀態

## 執行步驟（依序）

### 1. Remote-first sync health check

先跑 `bash ~/dotclaude/scripts/handoff-flow.sh` 注入的 preflight，再使用既有 `check-sync.sh` 掃 `<WORK_DIR>` 內所有專案（含 monorepo 根），確認：
- 每個都有 git remote 備份
- 沒有未 commit 的變更（modified 或 untracked）
- 沒有未 push 的 commit
- `.gitignore` 設定正確（沒漏掉 `.env` / 機密檔）

範例腳本：

```bash
# ~/.claude/skills/sync-health-check/check-sync.sh
# 對每個 repo 跑：
git -C "$repo" status -sb
git -C "$repo" log @{u}.. --oneline 2>/dev/null  # 未 push 的 commit
git -C "$repo" remote -v
```

發現 ❌ 高風險（沒 remote、有 secret 沒 gitignore）→ **先修才繼續**。
發現 ⚠️ 警告（未 commit / 未 push）→ 下一步處理。

### 2. 對今天動過的專案 `git status`

```bash
# 找今天有改過的專案
find <WORK_DIR> -maxdepth 2 -type d -name ".git" -newer /tmp/today-start | \
  xargs -I{} dirname {}
```

對每個跑 `git status`，看有什麼要 commit。

### 3. Commit + push

依 [auto-commit 規則](#auto-commit-規則) 處理。

未完成的功能 → **WIP commit**（只 commit、不 push）：

```bash
git commit -m "wip: <一句話進度>"
```

完成的段落 → **正常 commit + push**：

```bash
git commit -m "feat(<scope>): <what + why>"
git push
```

### 4. 寫 daily summary

路徑：`~/dotclaude/vibe-house-keeping/daily-summaries/YYYY-MM-DD.md`

沿用 `templates/daily-summary.md` 的訊息結構；Usage 回報自 2026-08-06 起跳過，不再新增 `Usage: <%>` 行。

### 5. Squad Syncup（你在 squad.json roster 內時必須有明確結果）

若今天的收工 prompt 已命中 squad roster，這一步不可默默跳過。先檢查 `skills/squad-syncup/squad.json` 與 `~/.config/squad-syncup/config.json`；config 的 `repo_path` 必須解析到目前 canonical 的 team-ai-ops clone。若 hook 已注入，照注入內容執行；若 hook 沒有注入或 `verify.sh` 失敗，立即走下方同一套 prose fallback，不得把 hook failure、`today-touched` 空結果或其他 sync warning 當成 skip 理由。

收尾前必須在報告中明確標示其中一種結果：`completed`、`user declined`、或 `blocked`（附原因）。只有 `user declined` 或 `blocked` 才能不 append status；不可無標記地結束收工。

承接步驟 4 已成型的當天摘要，額外草擬一版給 squad 用的精簡 3 行：
- 摘要：今天做了什麼（1 句）
- 現況／卡點：進行中或卡住的事
- 需要支援：需要誰幫忙，沒有就寫「無」

給本人審／改，確認後 append 進 `data/syncup/status/<你的名字>.md`（`## YYYY-MM-DD` 開頭一段）。這是新建立的習慣，不是假設已存在的——agent 起草，本人只需要審。JiaWen 使用長駐 `jiawen/data/squad-syncup` branch；PR 發出後直接 `gh pr merge --auto --merge`，不刪 branch，已有 open PR 就更新它。其他成員若要跟進，依 `skills/squad-syncup/SKILL.md` 自行採用自己的 branch 流程。

### 6. 更新 MEMORY

只記三件事：
- 各專案 last commit hash
- 當下狀態（🟢 / 🚧 / 🅿️ / ✅）
- 下一步

歷史細節留 daily summary，**MEMORY 保持精簡**——它會被全量 load 進每次對話的 context，太肥會吃 token。

### 7. WIP 狀態盤點

收工報告中段列出當日有觸碰的專案，每個標：

| 專案 | 狀態 | 下一步 |
|---|---|---|
| `<project-A>` | 🟢 進行中 | <一句話> |
| `<project-B>` | 🚧 卡關 | <等什麼> |
| `<project-C>` | 🅿️ 擱置 | <擱置原因> |

狀態變更（新進、卡關、結案）要同步更新 MEMORY Projects 區塊。

### 8. 跨裝置 ledger 確認

如果當日有：
- **開新專案** → 確認已寫進 `cross-device-sync.md`「🆕 新專案啟動」段
- **發現要在另一台做的事** → 寫進「🔴 Pending」段
- **完成 ledger 任務** → 從 Pending / 新專案啟動 搬到 Done 段

### 9. 確認 skills / memory 有無需要更新

如果今天有學到新規則、新偏好、新流程 → 看是否該寫進 memory 或更新 CLAUDE.md。

## Auto-Commit 規則

本流程允許 remote-first 的安全 fast-forward pull；remote behind 且 working tree dirty／diverged／unpushed 時必須先停下詢問，不 stash、不 hard reset。commit／push 仍遵守全域 commit confirmation 與跨團隊 push review 規則。

### 自動觸發 commit + push 的時機（無需用戶提示）

1. 任務段落完成（feature / bugfix）
2. 測試通過後
3. Build 成功後
4. 用戶確認 bug 已解決（說「好了」「可以」「先這樣」）
5. 切換任務前

### 自動觸發 WIP commit（只 commit，不 push）

- 任務進行到一半但用戶要先處理別的事
- 超過 5 個檔案有未提交變更（格式：`wip: <進度描述>`）

### Commit 原則

- **Conventional Commits**：`feat:` / `fix:` / `chore:` / `refactor:` / `docs:`
- 每個 commit 只做一件事，message 說明 what + why
- **不用 `git add .`**，明確指定檔案（避免誤加 secret / 大檔）

### 例外

- 用戶說「先不要 push」→ 只 commit
- 測試失敗 → 不 commit，先修好
- 破壞性 refactor → 等用戶確認方向
- **跨團隊 repo（不是自己 owned 的）→ 不自動 push**，先給 diff 等用戶確認

## 收工報告結構

```markdown
# 收工報告 — YYYY-MM-DD

## 今天做了什麼
<3-5 句話總結>

## Commits
- `<repo>`: `<hash>` <message>
- `<repo>`: `<hash>` <message>

## WIP 狀態盤點
| 專案 | 狀態 | 下一步 |
|---|---|---|

## 待處理 / 跨裝置交接
<有寫進 ledger Pending 的事>

## 同步健康
✅ 全綠 / ⚠️ X 件警告 / ❌ 需立即處理

## 隔天開工建議
<2-3 句>
```

## 範例收工執行

用戶輸入：「準備收工」

```
讓我先確認各專案同步狀態...

[bash: sync health check]

注意到 design-repo 還有 2 個 unpushed commits、worklog 有 1 個 untracked file。
先處理 design-repo...

[git push for design-repo]

worklog 的 untracked 是新的月度 HTML，要 commit 進 main 嗎？

[等用戶確認]

[commit + push]

正在寫今天的 summary...

[Write daily-summaries/YYYY-MM-DD.md]

更新 MEMORY 的 Projects 段...

[Edit MEMORY.md]

# 收工報告 — YYYY-MM-DD
...
```

## Failure handling

- Sync health check 發現高風險 → **不繼續**收工，先修。具體：沒 remote 的 repo 先 `gh repo create`、有 secret 在 git history 先 `git rm --cached` + 寫進 `.gitignore`
- Commit hook 失敗 → 修問題、不要 `--no-verify` 繞過。除非確定 hook 邏輯本身有 bug
- daily-summaries 目錄不存在 → `mkdir -p` 就好，不用問

## 設計原則

- **每個 commit 都是一個可獨立 revert 的單位**——不要混 feat + chore + docs 在同一個 commit
- **WIP commit 沒有羞恥**——做一半被打斷就 WIP，比堆滿 working tree 安全
- **daily summary 寫給未來的自己**——三個月後回來看，要能 5 秒鐘想起「那天我在幹嘛」
