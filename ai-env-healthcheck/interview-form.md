# AI 環境體檢 — 訪談表
_AI environment health check — interview form_

配合受訪者本機跑的 collector 一起用：macOS 用 `healthcheck.command`，Windows 用 `healthcheck-windows.ps1`（在受訪者平常的 PowerShell 環境裡跑）。訪談是分開的活動，script 產出的機械化報告不包含、也不能取代這份質性訪談。
_Use this alongside the participant's native collector: `healthcheck.command` on macOS or `healthcheck-windows.ps1` in their normal Windows PowerShell environment. Collection and interview are separate activities; the mechanical report does not contain or replace the qualitative interview._

## 怎麼用
_How to use it_

1. 受訪者跑 native 唯讀 collector，訪談者在旁邊解釋每一項在查什麼。Windows 上 JSON sidecar 留在本機就好，目前送件流程只收 Markdown 報告。
   _The participant runs the native read-only collector while the interviewer explains what each category observes. On Windows, keep the JSON sidecar local; only the Markdown report enters the current submission flow._
2. Collector 跑完之後，另外找地方跟本人聊下面的訪談題目，**全程錄影**（Zoom／Teams／QuickTime／macOS 內建螢幕錄製，或其他核可的 Windows 錄影工具都可以），講對講錯直接留在錄影裡，**不用手寫逐字記錄**。
   _After collection, interview the participant using the questions below and **record the entire conversation** (Zoom, Teams, QuickTime, macOS screen recording, or an approved Windows recorder). Correct and incorrect answers can remain in the recording; no verbatim transcript is required._
3. 錄影檔案自己收好——訪談者用 Mac 跑 `submit-report.command` 開 PR 時會被問路徑或核可的雲端連結，貼上就會補進報告。
   _Retain the recording yourself. `submit-report.command` on the interviewer's Mac asks for its local path or approved cloud link and appends that reference to the Markdown report._
4. 現場處理是分開的活動：要修東西前，先跟本人講清楚具體要改什麼、**先 preview 再動手**，取得本人口頭同意才能 apply。修復留下的 receipt 只是補充，不能取代錄影、同意跟訪談本身的證據力。
   _Any remediation is a separate activity. Explain the exact proposed change, preview it first, and obtain the participant's spoken consent before apply. A remediation receipt supplements—but never replaces—the recording, consent, and interview evidence._

## 訪談題目
_Interview questions_

### 平台使用習慣
_Platform workflow_

問法：「平常主要用桌面版／VSCode／終端機哪個？為什麼？」
_Ask: "Do you primarily use the desktop app, VS Code, or a terminal? Why?"_

記錄：偏好平台 + 原因。Windows 使用者另外問平常的 Claude shell 是 PowerShell 還是 Git Bash，不要只靠裝了哪個執行檔就自己推斷。
_Record the preferred platform and reason. On Windows, also ask whether their normal Claude shell is PowerShell or Git Bash; do not infer this solely from an installed executable._

### Path／Repo／Branch 紀律（情境題 + 現場考，不要只靠自陳）
_Path/repository/branch discipline (scenario plus observation)_

情境題（測知識）：
_Scenarios:_
- 「你今天要開始改一個新功能，會怎麼開始？」 _"How would you start work on a new feature?"_
- 「你在 branch A 改到一半，主管臨時要你緊急修另一個 bug，你會怎麼處理？」 _"You are midway through work on branch A when an urgent bug arrives. How would you handle it?"_

觀察重點：對方是不是清楚要開新 branch，並且用安全的 stash 或另開 worktree 來處理插進來的緊急事，而不是在同一個 branch 上混改。「我都直接在 main 上改」或兩個 session 混在同一個 branch 算沒掌握。
_Look for concrete use of a new branch and either a safe stash transaction or a separate worktree for the interruption. "I edit directly on main" or mixing two sessions on the same branch is a gap._

**現場考（測實際行為，比情境題硬）**：
_**Observed exercise:**_
1. 參考 collector 產出的「歷史工作路徑」清單，挑一個問對方是哪個專案。路徑名稱可能編碼過看不出來，答不確定也是有效證據，訪談者不可以自己亂猜幫他答。
   _From the collector's historical project-directory names, choose one and ask which project it represents. Encoded names can be ambiguous; uncertainty is valid evidence and the collector must not guess._
2. 請對方打開他們最近在用、自己選的一個專案，**不看螢幕**先口頭講出：現在是哪個 repo、哪個 branch。
   _Ask the participant to open a recent project of their choice and, **before looking**, state the current repository and branch._
3. 講完才准看終端機核對：
   _Then verify in their normal shell:_
   - macOS／Git Bash：`pwd && git branch --show-current`
   - PowerShell：`(Get-Location).Path; git branch --show-current`
4. 記錄講對／講錯，錯的話是不知道 repo、不知道 branch，還是兩個都不知道。
   _Record whether the prediction was correct and whether any mismatch concerned the repo, branch, or both._

### 多工需求
_Multiple sessions_

問法：「會不會同時開多個 Claude session？做什麼用途？」
_Ask: "Do you run multiple Claude sessions at once? For what work?"_

追問：知不知道 git worktree？還是在同一個 branch 開兩個視窗硬改（這是危險做法，要點出來）。記錄多工情境，以及目前的做法有沒有安全隔離改動。
_Follow up on whether they know Git worktrees or instead open multiple windows on the same branch. Record the scenario and whether the current method isolates changes safely._

### 設定可攜性與復原需求
_Configuration portability and recovery_

問法：
_Ask:_

- 「你會不會在多台裝置上使用 Claude？」 _“Do you work with Claude on more than one device?”_
- 「換裝置時，希望 Claude 設定有備份或可以復原嗎？」 _“When replacing a device, do you want your Claude configuration backed up or recoverable?”_
- 「目前有沒有在某個 source tree 維護這些設定？」 _“Do you already maintain that configuration in a source tree?”_
- 「設定怎麼進到實際的 `.claude` runtime：link/junction、copy/install script，還是其他方式？」 _“How does it reach the live `.claude` runtime: links/junctions, a copy or install script, or another mechanism?”_

記錄本人需求與目前 workflow。機械檢測沒看到 link 是中性結果，不算失敗；可能代表只在本機使用，也可能是用不靠 link 的部署方式。Link/junction 修復一律維持人工處理。
_Record the participant's need and current workflow. No detected mechanical link is neutral—not a failure—and may mean local-only use or a link-free deployment mechanism. Any link/junction repair remains manual._

### 痛點
_Pain points_

問法：「用 Claude Code 最卡的地方是什麼？」
_Ask: "What is the most frustrating part of using Claude Code?"_

開放式記錄即可，不用硬套進預先定義的分類。
_Record the response without forcing it into a predefined category._

## 現場處理原則
_On-site handling boundaries_

**只有 account-aware cache finding 可機械化 preview／修復：**
_**Only the account-aware cache finding supports mechanical preview/remediation:**_
- Collector 依 settings 判斷：internal AI gateway endpoint 是 ENTERPRISE；沒有 `ANTHROPIC_BASE_URL` 是 VENDOR；其他 endpoint 只記錄 unknown/custom，不自動修。
  _The collector infers ENTERPRISE from the internal AI gateway endpoint and VENDOR from an absent `ANTHROPIC_BASE_URL`. Any other endpoint is recorded as unknown/custom and is never auto-repaired._
- ENTERPRISE 必須 `ENABLE_PROMPT_CACHING_1H="1"` 且沒有 `FORCE_PROMPT_CACHING_5M`；VENDOR 本身預設 1hr，沒有 1hr key 是健康狀態，但任何 5m override 或非 `"1"` 的 1hr key 都是 fail。
  _ENTERPRISE requires `ENABLE_PROMPT_CACHING_1H="1"` with no `FORCE_PROMPT_CACHING_5M`. VENDOR already defaults to one hour, so an absent 1-hour key is healthy; any 5-minute override or non-`"1"` 1-hour key fails._
- Windows 修復先 preview；apply 需要本人同意、指定 `prompt-cache-ttl` finding ID 與 `-Apply`。ENTERPRISE 對齊 1hr；VENDOR 移除 cache overrides；其他情況拒絕。
  _Windows remediation previews first. Apply requires participant consent, the exact `prompt-cache-ttl` finding ID, and `-Apply`. ENTERPRISE is aligned to one hour; VENDOR cache overrides are removed; all other cases are refused._
- 家目錄直屬 Git checkout 仍是 containment fail，但搬移前要另行確認每個路徑、乾淨狀態、remote／未推送 commit、相依的 script／IDE workspace／symlink、目標 project folder、備份、驗證與本人同意。
  _A Git checkout directly under the user profile remains a containment failure, but relocation separately requires path, clean-state, remote/unpushed-commit, dependency, destination, backup, verification, and consent checks._

**只能人工處理，這個 workflow 裡不自動化：**
_**Manual handling only; do not automate in this workflow:**_
- Claude Code、VS Code、擴充套件、Git、桌面 App 的安裝／更新
  _Claude Code, VS Code, extension, Git, or desktop-app installation/update._
- Repo 搬移、髒的 worktree、branch 操作、commit/push、建立 remote，或改寫歷史
  _Repository movement, dirty worktrees, branch operations, commit/push, remote creation, or history rewrite._
- Secret 輪替、清歷史、刪憑證，或聲稱補 `.gitignore` 就能修好一個已經進版控/已外洩的 secret
  _Secret rotation, history cleanup, credential deletion, or claiming `.gitignore` repairs an already tracked/exposed secret._
- PowerShell／Git Bash profile 編輯、PATH／登錄檔異動、link/junction 修復、plugin/skill/MCP 移除、無效 JSON 取代，或代替本人重寫 CLAUDE.md/MEMORY.md
  _PowerShell/Git Bash profile edits, PATH/registry changes, link/junction repair, plugin/skill/MCP removal, invalid-JSON replacement, or human-authored CLAUDE.md/MEMORY.md rewrites._
- 沒有當下受訪者所屬團隊的既定政策依據，不做 model/routing 相關變更
  _Model/routing changes without current participant-specific team policy._

**純資訊蒐集：**
_**Information only:**_
- 外掛、MCP、skill 清單、歷史路徑名稱，unknown/custom endpoint 的 account type 確認，以及機械檢測沒看到配線時的可攜性需求／部署方式
  _Plugins, MCPs, skills, historical path names, account-type confirmation for unknown/custom endpoints, and portability need/mechanism when no wiring is mechanically detectable._
- 因政策、權限或 Constrained Language Mode 導致的 Windows-only `error` 或證據不完整的發現，記錄限制本身就好，不要為了拿到更完整證據而放寬管控。
  _Windows-only `error` or reduced-evidence findings caused by policy, permissions, or Constrained Language Mode. Record the limitation rather than weakening controls._
