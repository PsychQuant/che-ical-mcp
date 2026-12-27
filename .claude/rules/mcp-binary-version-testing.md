# MCP 功能驗證：先確認測試表面的 binary 版本，再選路徑

Binary 更新（release／plugin-update）後，**session 內的 MCP server 仍是舊版** — 它是
session 啟動時 spawn 的長駐 process，重啟 Claude Code（或 Claude Desktop `Cmd+Q`）
之前不會換 binary。驗證新功能時選錯表面，會拿舊 binary 的行為當新功能的證據（或反過來）。

**而且「重啟＝換新版」也不保證成立**（wrapper failure-cache 坑，見下節）— 所以
行為探測不能因為「我剛重啟過」而省略。

## 鐵律：動手前先做行為探測，不憑假設判定版本

對測試表面呼叫**新版才有的欄位或 tool**，從回應判定版本。例：v1.16.0 的
`create_event` 回應會 echo `excluded_occurrence_dates` + `exclusion_count`；v1.15.0
的舊 parser 靜默忽略該欄位、回應無此欄。一次呼叫即分辨，成本近零。

**兩個方向都踩過**（2026-08-31，#186 undo 補驗）：
- 假設「session MCP = 舊版不可用」而不探測 → 繞路手寫 JSON-RPC harness（浪費，且引入新 confound）
- 反方向同樣危險：假設 session MCP 已是新版 → 舊 binary 靜默忽略新欄位，測試「通過」但什麼都沒驗到

## 三個測試表面的特性（封閉列舉 — 只有這三個，不得類推第四種）

| 表面 | Binary 版本 | 長駐狀態（undo stack 等） | read-after-write |
|------|------------|--------------------------|------------------|
| **Session MCP tools**（`mcp__che-ical-mcp__*`） | session 啟動時的 `~/bin/CheICalMCP`（更新後 = **舊版**，重啟才換） | ✅ 有 | ✅ 正常 |
| **`--cli` 單發**（`<binary> --cli` 或 stdin JSON） | 指定路徑的 binary — 可直接指 `mcpb/server/CheICalMCP`（**剛 build 的最新版**） | ❌ 無 — 每次呼叫是獨立 process，in-memory 狀態（undo/redo stack）隨 process 消失，`undo` 永遠回 "Nothing to undo" | ✅ 跨 process 讀正常 |
| **手動 spawn stdio server**（JSON-RPC pipe 長駐 process） | 指定路徑的 binary | ✅ 有 | ❌ **不可靠** — 同 process 內緊接查詢讀不到剛寫入的事件（加 1.5s pacing 亦然，2026-08-31 實測）；list 斷言面失效，只有 tool 回應訊息可作證據 |

## 路徑選擇（依待驗功能的性質）

1. **Stateless 功能**（欄位驗證、事件建立/查詢/排除語意）→ `--cli` 指向 repo 內剛 build
   的 binary。每次 fresh process、跨 process 讀正常，是 release 前實機驗證的首選。
2. **Stateful 功能**（undo/redo、任何 in-memory 跨呼叫狀態）→ 唯一乾淨表面是
   **重啟後的 session MCP tools**。`--cli` 結構上驗不了（per-process stack）；手動
   spawn 只能拿到 tool 回應訊息級的證據（"Undone batch (3 operations)" 可證機制在動，
   但「事件真的回來了」的 list 斷言會被 read-after-write confound 汙染）。
3. Release／plugin-update 完成的報告**必須明示**：「本 session 的 MCP server 仍為
   舊版 vX，重啟後生效」— 別讓下一個動作在錯的表面上驗證。

## Wrapper failure-cache 坑：重啟後 binary 仍可能是舊版（2026-08-31 實踩）

Plugin 的 wrapper（`plugins cache .../bin/*-wrapper.sh`）負責 auto-download：spawn 時比對
plugin.json 版本 vs `~/bin/.<Binary>.version` sidecar，不一致就下載 + atomic swap。
**它的前提是 wrapper 被 spawn** — 而有一條安靜的失效鏈會讓這個前提落空：

1. Release 後第一次重啟：wrapper 開始下載新 binary（19MB 級）→ 超過 Claude Code 的
   30 秒 MCP connect timeout → `plugin:<name>` 連線標記失敗；
2. Claude Code 把該失敗 **cache 15 分鐘**（「Skipping connection (recent failure cached)」）；
3. 15 分鐘內再重啟：plugin server 連線**直接跳過、wrapper 不被 spawn** → auto-download
   不觸發 → `~/bin` 停在舊版；
4. 整條鏈**無錯誤訊息** — 唯一可見訊號是 session-start hook 的「vX → vY available」提示，
   以及行為探測的結果。

**處置**（不是手動 curl — 用 plugin 自己的機制）：直接執行 plugin cache 裡最新版目錄的
wrapper 一次，stdin 給 EOF 讓 server 下載完即退出，再驗版本與 sidecar：

```bash
WRAPPER=~/.claude/plugins/cache/<mp>/<plugin>/<newest-ver>/bin/*-wrapper.sh
timeout 90 $WRAPPER </dev/null 2>&1 | head -5   # 看到 "installed vX.Y.Z" 即成功；看到 "goes on in the background"（#703）就等一兩分鐘再驗
~/bin/<Binary> --version && cat ~/bin/.<Binary>.version
```

注意：換完檔案後，**已在跑的 server process 仍是舊 binary**（atomic mv 不影響 running
process 的 inode）— 本 session 的探測結果不會因此改變，下次 spawn 才是新版。drift banner
的「N stale processes」多半就是這些活 session 的舊 server，各 client 重啟自然汰換，
不需要 pkill。

## Wrapper 抓不到新版時不再跑舊版（#703）

上一節的 30 秒逾時不是唯一原因。2026-12-11 v1.24.0 出版後的重啟，wrapper 有被 spawn、也決定要下載，但它不帶認證向 `api.github.com` 問資產網址，沒拿到（符合匿名額度用完，當時沒有直接看到），於是印一行 `no download URL found, keeping existing binary` 並啟動舊 binary。plugin 的 MCP log 才看得到那一行。

#703 之後的 wrapper：

- 釘住的版本從固定網址 `releases/download/v<版本>/CheICalMCP` 下載，不經 API。
- 下載在背景程序裡跑，wrapper 最多等 20 秒；client 結束 wrapper 不會中斷下載。所以 plugin 更新後的第一次啟動可能連線失敗，過幾分鐘（上一節的 15 分鐘 failure cache 照樣適用）再啟動就是新版。
- 已安裝的 binary 比 plugin 的版本舊、而這一版又裝不起來時，wrapper 以 1 結束、不啟動舊 binary，stderr 寫出 plugin 的版本、已安裝的版本與原因。這時 session 裡看到的是 server 連線失敗，不是舊版的工具。
- 兩種情況照舊啟動已安裝的 binary 並印警告：釘住的資產網址本身回 404（那個 tag 還沒有 release 或沒有資產；發版 commit 進預設 branch 到 release 發布之間就是這樣），以及釘住的 release 自己的資產回報較舊的版本或沒有版本。

所以行為探測仍然要做：server 連得上不代表是新版（上面這兩種情況）；連不上時先讀 plugin server 的 log 找 `The older binary is not started` 那一行。

## 事故記錄（為什麼是規則不是備忘）

2026-08-31 #186 undo 補驗：v1.16.0 出貨後要驗 #182/#185 的 undo 新行為。先假設
session MCP 不可用（未探測）→ 手寫 stdio harness → 三個 FAIL 全是 harness confound
（read-after-write）而非產品 bug，浪費兩輪偵錯；使用者指正後改用 session MCP 行為
探測，一次呼叫即確認 server 為 v1.15.0。手動 harness 唯一的淨收穫是 tool 回應級
證據（#185 batch undo 機制證實）與一個真訊號（series restore `ekcaderrordomain
1010`）— 但兩者本可在重啟後 30 秒內以乾淨表面取得。

2026-08-31 v1.16.1 wrapper failure-cache：release + plugin sync 完成後重啟，預期
「wrapper 會 auto-download、session server 是新版」— 行為探測卻顯示 server 仍是
v1.16.0。追查發現 plugin server 連線被 15 分鐘 failure cache 跳過、wrapper 從未被
spawn（上節整條鏈）。手動執行 plugin cache 的 wrapper 一次即完成下載。若當時未探測
而直接在 session MCP 表面驗 v1.16.1 的新行為，會拿舊 binary 的結果當新版證據 —
正是本規則鐵律要防的方向之二。

## 裝置檢查的拋棄式日曆與清單：只寫、只刪這一次建立的（#687）

每一節 Release gate 建立、刪除、查核拋棄式日曆與提醒事項清單（以下都叫日曆）時照這一節做；那一節的收尾句與這裡不同時，以這裡為準。

1. **名稱**：含那一節的 issue 號與這一次才有的字尾（日期、時間與序號，例如 `#544 1228-0512 a`）。同一次執行裡，用過的名稱不再用，刪掉的也一樣。
   例外只有步驟本身要驗同名的這三處：#437 第 1 步、#273 第 3 步、#287 第 6 步；同名的每一個各自記下 `id`。
2. **建立**：先用 `list_calendars`（不帶 `type`，日曆與提醒事項清單都列）在本機查這個名稱，不分大小寫；已經有同名的日曆或清單就換一個字尾，上面三處例外除外。然後建立，照回應做：
   - `action` 是 `created`：在本機記下名稱、`id` 與它是日曆還是清單，它才是這一次建立的。之後改了它的名稱，新的名稱也記下。
   - 回 `skipped`（同名的已經在）：換一個字尾再建；那一個不是這一次建立的，不寫、不刪，也不用它回的 `id`。
   - 回錯誤或沒有回應：不知道有沒有建出來。記下名稱為「結果不明」，換一個字尾再建。
   使用者手動建的（Google 等來源）由使用者確認是新建的，由使用者刪。
3. **刪除**：不論做完、停下或失敗，都用 `delete_calendar` 依第 2 項記下的 `id` 刪掉這一次建立的，只刪這些。回「Calendar not found」時它已經不在，算刪掉了。
   那一節自己寫了收尾步驟時（例如 #537 的 GC、GD），刪除照那些步驟與它們要求的旗標；它們留下的，這裡不再刪，也不照第 5 項對照，只照那一節記下。
4. **查核**：刪除之後隔一分鐘以上，用 `list_calendars` 數兩次。不帶 `type` 時它也列出提醒事項清單，兩種都要數。結果在本機過濾，只看名稱含那一節 issue 號的，
   其他日曆的名稱、`id` 與來源不顯示、不記下。
5. **數到的每一個**，依序對照，第一個符合的就是。這是封閉列舉，只有這四類，不得依性質相似類推：
   - (a) `id` 是第 2 項記下的：刪除沒有生效。再依這個 `id` 刪一次，再數；還在就在本機記下、交給維護者，這次查核不通過。
   - (b) `id` 沒有記下，但名稱與第 2 項記下、由這一次建立的某一個完全相同（改名前後的名稱都算），而且同樣是日曆或同樣是清單：這一次刪掉的以新的 `id` 回來了（iCloud，#416、#532）。
     依新的 `id` 刪，帶 `require_empty: true`：它在現在前後約 200 年、已同步到這台 Mac 的事件裡找，空的才刪。刪掉了就再數一次，沒有了就通過，並記下它回來過；
     被拒絕（裡面有事件）或回錯誤時不拿掉 `require_empty`，留著它，在本機記下、交給維護者，這次查核不通過。是不是空的由這次刪除決定，不由列出的結果決定。
   - (c) 名稱與第 2 項記下「結果不明」的某一個相同：分不出是不是這一次建出來的。不寫、不刪，在本機記下、交給維護者，這次查核不通過。
   - (d) 其他：不是這一次建立的。不寫、不刪、不判斷是誰的，不影響這次查核。
6. **公開的紀錄**只寫數目與屬於上面哪一類，不寫 `id`、來源與名稱（那一節明寫可以寫的拋棄式標題除外）。

## Release gate：undo post-state guard（#236）

#236 的 guard（item 在操作之後被改過時，undo / redo 拒絕寫入）只有純邏輯部分有單元測試：
欄位比對、resolve → refresh → compare 的順序（`UndoTargetCheck`）、拒絕方式的選擇、batch
順序。`executeUndo` / `executeRedo` 裡圍繞它們的 EventKit 呼叫沒有任何自動測試，而 undo 是
stateful，`--cli` 走不到（見上表）。**出 #236 的那個版本打 tag 之前**，在重啟後的 session
MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#236` 的拋棄式日曆與清單，至少驗：

1. `create_event` → undo 刪掉它；`create_event` → 在 Calendar.app 改標題 → undo 拒絕並列出
   `title`、`undo_history` 仍有該筆、`discard_id` 可移除。
2. 每週系列 → 在 Calendar.app 單獨改其中一個場次 → undo 以 `modified_occurrences` 拒絕，什麼都沒刪。
3. 一次性（不重複）事件的 `update_event` → 手動把欄位改回原值 → undo 成功。
4. `complete_reminder` → undo 還原；redo 再完成一次。
5. 帶欄位建立 → 等至少 60 秒 → 不做任何修改 → undo 要成功刪掉：(a) 有鬧鐘、`location` 字串、
   非本機 `timezone` 的事件；(b) 全天事件（EventKit 存檔前就會自動加一個預設鬧鐘，紀錄裡已有它）；
   (c) 有 `due_date` 與 `location_trigger` 的提醒事項。任何一個以 `calendar` / `timezone` /
   `alarms` / `structured_location` / `list` 拒絕，就是有欄位在同步後自己變了，要加豁免。
6. 用 `recurrence.excluded_occurrence_dates` 建立的系列 → undo 一次刪掉整個系列，不出現
   `modified_occurrences`。#182 的「排除日是被移除的場次、不是被單獨修改的場次」只在 iCloud
   看過（2026-10-05）；有其他來源（Google、Exchange）的帳號時，在那裡再做一次。
7. 循環事件的 update-undo 一律拒絕、什麼都不寫、紀錄被丟棄（訊息說要改回請到行事曆），只有一個例外：iCloud
   上經系列自己的 id、span `all`、只改 title / notes / location、而且有結束的系列，它的 undo 會還原（#263，見
   〈循環事件整串修改的 undo（#263）〉一節）。逐項各做一次，
   每項都用新建的拋棄式系列：
   (a) 帶 `occurrence_date` 改一個場次 → undo 拒絕（`undo_history` 原本列為 `Updated recurring
       event: … (undo not available)`）→ 再 undo（create-undo）以 `modified_occurrences` 拒絕，系列完整；
   (b) `span: "future"` → undo 拒絕 → create-undo 以 `recurrence` 拒絕，訊息說系列被縮短、只給放棄
       （`discard_id`），不叫人改回；
   (c) `span: "all"` 改 `start_time`（或在不設結束的系列上改 title）→ undo 拒絕、紀錄被丟棄，系列每個場次都還在
       （**只在拋棄式日曆上測**；#262 修正之前的 binary 會刪掉真實系列的其餘場次）。#263 起，iCloud 上有結束的系列
       只改 title / notes / location 的 span `all` 會還原，不在這一步，見 #263 一節；
   (d) 一次性事件加上重複規則 → undo 拒絕；(e) 系列 `clear_recurrence` → undo 拒絕；
   (f) 用場次自己的 id（`<series>/RID=…`）改一個已 detached 的場次 → undo 拒絕；
   (g) 一次性事件改標題 → 再加上重複規則 → undo（拒絕並丟棄）→ undo：以「it repeats now」拒絕並丟棄，
       什麼都沒寫；(h) 一次性事件改標題 → 在別的 app 讓它變成重複事件 → undo：同 (g)。
   另外在別的 app（或另一個 process）只改一個場次的時間、只改一個場次的鬧鐘 → create-undo 以
   `modified_occurrences` 拒絕。(i) 一次性事件 `move_events_batch` 到另一個拋棄式日曆 → undo 搬回
   （對照組）；再做一次，搬移後在別的 app 讓它變成重複事件 → undo：「Cannot undo the move …
   it repeats now」，丟棄、什麼都沒寫。
8. 循環提醒事項完成後滾到下一個場次 → undo：紀錄被丟棄（#204 的訊息，或沒有場次快照的紀錄的
   successor-shape 訊息），什麼都沒寫到下一個場次，較舊的紀錄可以 undo。
9. **非 iCloud 來源的對照組**（有 Google 或 Exchange 帳號時）：在該來源的拋棄式日曆建一次性事件 →
   `update_event` 改標題 → undo 要成功還原；另建一個一次性事件 → `move_events_batch` 到同來源的另一個
   拋棄式日曆 → undo 要成功搬回。若以「it is an edited occurrence of a series now」拒絕，
   就是該來源把一次性事件回報成 detached（`isDetached` 誤判），要回報、別在真實資料上依賴這兩條 undo。
   另建一個一次性事件 → `update_event` 帶 `recurrence`、不帶 span，要成功（#434）：單一場次的拒絕也看
   `isDetached`，誤判的來源會把一次性事件當成單一場次拒絕，訊息說它是 edited on its own。
   另在該來源的兩個拋棄式日曆做第 10 步（經 stand-in 的整串搬移之 undo，#369）：它靠搬移後舊的系列物件
   回報新日曆，這只在 iCloud 看過（2026-11-04）。若 undo 以「still resolves, but neither the series nor an
   occurrence that could stand in for it can be read」拒絕，就是該來源的舊物件回報的還是原日曆，要回報。
   也在該來源的拋棄式日曆做第 11 步（#377）：它靠舊的系列物件 refresh 失敗、仍掃得到最早剩下的場次，且該場次
   的開始時間晚於 create 紀錄的開始時間（`created.startDate`），這只在 iCloud 看過（2026-11-04）。若 undo 以
   「although an occurrence of it can still be read」的中性訊息拒絕，就是該來源最早剩下的（未單獨修改的）場次
   沒有晚於紀錄的開始時間，要回報。已知限制（低可能性，不修）：第一個場次還在但被單獨改過、而系列物件又因別的
   原因 refresh 失敗時，掃描會跳過它（detached），訊息會把它說成「第一個場次被刪」。
10. **經 stand-in 的整串搬移之 undo（#369）**：系列的建立與刪第一個場次要用 `--cli`（各自獨立的 process）做，
    不要在 session MCP 上做，讓這兩個寫入不進 session 的 undo stack，最上面兩筆才會是 (b) 列的那兩筆。拋棄式日曆 A、B（同一 iCloud 帳號）：
    (a) `--cli`：在 A 建每週 5 次的系列 → `--cli`：`delete_event` span `this` 刪第一個場次；
    (b) session MCP：在 A 建一筆一次性事件 → `move_events_batch` 用系列的 bare id、span `all` 搬到 B
        （`in_place`、id 不變、B 有 4 個場次）。此時 `undo_history` 最上面兩筆由上而下是
        「Moved event」、「Created event: <一次性事件>」；同一個 session 先做過第 1–9 步時，
        它們下面還有那些步驟留下的紀錄，這是預期的；
    (c) `undo`：4 個場次回到 A、id 不變 → `undo`：刪掉那筆一次性事件（堆疊沒被卡住）。
    (d) 已經在 Calendar.app 搬回去的情況：重做 (a)(b)，undo 之前先在 Calendar.app 把整個系列搬回 A →
        `undo` 要被接受，而且什麼都沒改：所有場次仍在 A、id 不變。這一項依賴兩件沒驗過的事：Calendar.app 搬回後
        bare id 仍解析得到，以及舊的系列物件改回報 A。若 undo 以上面第 9 步引的 residual not-found 拒絕（什麼都沒寫、
        紀錄保留），記錄下來回報到 #369，當成已知限制，不是安全問題；以其他方式寫入才是 bug。
    再做一次 edited-before 形狀：(a) 之後用 `--cli` 的 `update_event` span `this` 單獨改第一個剩下的場次，
    再做 (b)(c)，4 個場次（含被改過的）都回到 A。
    **系列的 create-undo 會被拒絕**：在 session MCP 上建系列、刪第一個場次之後，undo 過了 delete-undo，
    create-undo 會以「Cannot undo the creation of the recurring event … first occurrence is deleted」拒絕、什麼都
    沒寫、紀錄保留（#377，見第 11 步），會卡住下面的紀錄，所以 (a) 才要放在 `--cli` 做。2026-11-04 已用 repo 內 build 的 binary 以單一 stdio process 做過 (b)(c) 與 edited-before 形狀，
    跨 process 的 `list_events` 確認結果；出版前在重啟後的 session MCP 上重做一次。跨帳號搬回（拒絕、紀錄保留）
    沒有在裝置上驗過：只在有第二個帳號的拋棄式日曆時做。
11. **第一個場次被刪掉之後，系列的 create-undo（#377）**：拋棄式日曆（名稱含 `#377`）。session MCP：建每週 5 次的
    系列 → `delete_event` span `this` 刪第一個場次 → `undo`（delete-undo：把那個場次還原成一次性事件）→ `undo`：
    要以「Cannot undo the creation of the recurring event '…': the series this undo would delete no longer reads,
    while a later occurrence of it remains …」拒絕，什麼都沒寫（`list_events` 仍是 4 個系列場次加 1 個一次性事件），
    `undo_history` 最上面仍是「Created event」。訊息的最後一句要是「…call undo with discard_id set to its id; the series
    can then be deleted by hand if it should still go.」，不點名任何刪除工具（刪不刪是使用者的事）。照訊息的順序走：
    先 `undo` 帶該筆的 `discard_id` 移除它；之後測試者**自己**用 `delete_event` span `all`、系列的 bare id 刪掉剩下的
    場次（成功，`undo_history` 最上面變成這筆 delete）。順序反過來會失敗：delete 的紀錄會蓋在 create 上面，
    `discard_id` 只能移除最上面那筆。
    若回的是原本的「not found under its recorded identifier」，就是系列的 bare id 在該來源上已經解析不到（不是 #326
    的形狀），探測位置要移；若回的是「although an occurrence of it can still be read」的中性訊息，就是 stand-in 的開始
    時間沒有晚於紀錄裡的開始時間（`created.startDate`）；兩種都回報到 #377。
    **edited-before 形狀**：另建一個系列，用 `--cli` 刪第一個場次、再用 `--cli` 的 `update_event` span `this` 改第二個
    場次的標題（兩個寫入都不進 session 的 undo stack）→ session `undo`：同樣的拒絕（stand-in 是第三個場次）→
    `discard_id` 移除 → 測試者自己 `delete_event` span `all`、系列的 bare id：**不會被拒絕**，系列經那個被單獨改過的場次
    （第一個剩下的場次）以 span `future` 整串刪掉，回 `deleted`，帶 `occurrence_id`（那個場次）與 `undo_note`（這筆刪除不能
    undo：undo 會拒絕並丟掉它的紀錄），讀回 0 個場次。這是 #428 的路（見〈場次自己的 id 上的 span all（#416）〉一節的
    「系列 id 走到第一場」）；#428 之前的 build 在這裡回 edited-before 的拒絕。2026-11-13 在 Google 的拋棄式日曆上用
    `main` 在 `ba98641` 的 release build（`--version` 印 1.23.0，但它是 v1.23.0 切出之後的 `main`，含 #428；發布的 v1.23.0 不含 #428，在這一步會回 edited-before 拒絕）以長駐 stdio server 量過一次（#547）；這個形狀在 iCloud 沒有用這個 build 量過。
    **edited-after 形狀**：另建一個系列，用 `--cli` 刪第一個場次、再用 `--cli` 改第三個場次（在 stand-in 之後）的標題 →
    session `undo`：同樣的拒絕 → `discard_id` 移除 → 測試者自己 `delete_event` span `all`：**連被單獨改過的第三個場次也
    一起刪掉**。這是 `delete_event` 的預期行為（它不做 create-undo 的 `modified_occurrences` 檢查），不是 undo 的；也正是
    訊息不點名刪除工具、把刪除留給使用者手動做的原因。
    2026-11-04 已用 repo 內 build 的 binary 以單一 stdio process 在 iCloud 做過這三個形狀（含 discard 再 delete 的順序，
    跨 process 的 `list_events` 確認；edited-after 形狀刪除前有 4 個場次、含改過的那個，刪除後 0 個）。那次的 build 在 #428
    之前，edited-before 形狀最後的刪除回的是當時的 edited-before 拒絕，不是上面寫的整串刪除（#547）；出版前在重啟後
    的 session MCP 上重做一次。
12. **還原目標日曆不見了（#269）**：拋棄式日曆（名稱含 `#269`）。session MCP：
    (a) 在日曆 A 建一次性事件 → `delete_event` → 刪掉日曆 A → `undo`：要以「Cannot undo the deletion of an event
        (event '…'): the calendar it was in when it was deleted is not available (deleted, or its account turned off or
        still syncing); it was not found under its recorded identifier.」拒絕，訊息裡**沒有日曆名稱也沒有帳號**（#37、
        #290），什麼都沒寫、`undo_history` 最上面仍是「Deleted event」，最後一句是「To go on, ask the user whether to give
        up this undo; if they agree, read undo_history and call undo with discard_id set to its id.」，不點名任何其他工具
        → `undo` 帶該筆的 `discard_id` 移除它；
    (b) 日曆 C、D：在 C 建一次性事件 → `move_events_batch` 搬到 D → 刪掉日曆 C → `undo`：「Cannot undo the move of an
        event (event '…'): the calendar it was moved from is not available …」，事件仍在 D → `discard_id` 移除；
    (c) 經 stand-in 的整串搬移（第 10 步的 (a)(b)）之後刪掉 A → `undo`：同 (b) 的訊息，系列仍在 B。PR #389 第二輪起
        move 臂先讀日曆、再做 #236 的檢查，所以這個訊息由 move 臂的 `restoreCalendar` 丟出；`SeriesMoveUndo.decide` 那一處
        只在兩次讀取之間日曆剛好被刪時才會走到。
    (d) 對照組（日曆還在）：在拋棄式日曆建一次性事件 → `delete_event` → `undo`：要成功還原（這次讀日曆會先做 Calendar
        access 檢查，日曆在就不會被判成不見）。
    (e) update-undo 那一臂：日曆 C、D：在 C 建一次性事件 → `update_event` 帶 `calendar_name` 把它從 C 改到 D → 刪掉日曆 C
        → `undo`：「Cannot undo the update of an event (event '…'): the calendar it was in before the update is not
        available …」，事件不變（仍在 D、欄位是更新後的值），`undo_history` 最上面仍是「Updated event」→ `discard_id` 移除。
    (f) occurrence-delete 那一臂：在日曆 A 建每週 3 次的系列 → `delete_event` span `this` 刪第二個場次 → 刪掉日曆 A →
        `undo`：「Cannot undo the deletion of an occurrence of an event (event '…'): the calendar it was in when it was
        deleted is not available …」，什麼都沒寫，紀錄保留 → `discard_id` 移除。
    若回的仍是「Calendar not found: <identifier>」，就是測試表面還是舊 binary。2026-11-04 已在 iCloud 用 repo 內
    build 的 binary 做過 (a)(b)(c)（PR #389 第一輪 verify 前的版本，當時的訊息還帶日曆名與帳號）；第一輪修正後的
    binary 重做了 (a)(b)(d)，訊息只寫事件名、沒有日曆名與帳號，(d) 成功還原（結果見 #269 的 Verify-fix）；(c) 沒有
    用修正後的 binary 重做。**出版前仍欠**：用修正後的 binary 做 (c)，以及第一次做 (e)(f)。最初那次的細節：(a)(b) 各在一個 stdio process 裡，(c) 的系列建立與刪第一個場次用 `--cli`、搬移與
    undo 在一個 stdio process 裡；三者都回上面的訊息、`discard_id` 都移除了該筆，跨 process 的 `list_events` 確認事件
    仍在搬去的日曆。(c) 從訊息分不出是 `decide` 還是 move arm 丟的（兩處同一個訊息）。update-undo 的那一臂沒有在裝置上做。
    出版前在重啟後的 session MCP 上重做一次。

結果記在 #236。結束後刪掉拋棄式日曆與清單。

## Release gate：長期系列的整個系列刪除 undo 與重複防護（#319、#321）

> **#527**：這條 undo 路徑裡的時段比對（`SeriesExceptionsUndo.restore`、`SeriesExceptionsRestorer.restore`、`SeriesExceptionsPlanner.surplusSlots`）
> 改成不逐一掃描。這項改動沒有裝置上的證據（undo 有狀態，`--cli` 走不到），只有與前一版程式逐一比對的測試。本節第 1、3、4、5、6、7、9 步
> 有整個系列的刪除與它的 undo，會走到這三處的比對。第 2、8 步沒有整個系列的刪除（第 2 步是單一場次的刪除與 undo，第 8 步是 split move 的 undo），
> 不擷取視窗，也走不到這三處。會走到的那七步都走不到 `SeriesExceptionsUndo.restore` 裡唯一新增的分支：兩個紀錄視窗重疊處的
> 場次只取一次（`DistinctInstants.insert` 回 false）。紀錄要有兩個視窗，系列必須是次數型、刪除在第一場之後超過 1093 天、而且最後可能的時段在
> 第一場之後超過 1458 天（結束推算不出來的次數型系列只看前一個條件；`SeriesExceptionsUndo.capture`、`SeriesExceptionsPlanner.deleteWindow`）。第 1、4、5、9 步的系列沒有結束，第 6 步的有結束日，第 3 步的次數型系列是剛建立的，
> 第 7 步的 450 次一三五系列最後可能的時段在第一場之後 1057 天，所以都只記一個視窗（`SeriesDeleteWindowTests.testTheOtherGateShapesRecordOneWindow` 對這四種形狀呼叫 `capture`）。
> 第 10 步是為這個分支加的，**還沒做過**。出含 #527 的版本之前，第 1 到 10 步都要做，結果也記在 #527。

#319 的視窗位置（`SeriesExceptionsPlanner.deleteWindow`）與 #321 的重複防護（系列識別碼與規則時段，
`SeriesRecreations`）只有純函式、記憶體內 store 與原始碼結構的測試。依賴而沒量過的裝置行為：開始於
多年前的系列，刪除前後的場次能在一次查詢內列出且 `/RID=` 照舊；整個系列 undo 重建的系列，其場次讀回
的 identifier 是新系列的 id、`occurrenceDate` 等於規則時段（`OccurrenceSlotGuard.holder` 用它）。undo 是
stateful 的，`--cli` 走不到（見上表），所以**出 #319／#321 的那個版本打 tag 之前**，在重啟後的 session
MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#319` 或 `#321` 的拋棄式日曆。每一步建的系列用自己的
標題（例如「#321 step 4」），因為 `create_event` 會把同一日曆裡 30 秒內同標題同開始的事件當成重複而略過；
每次建立都確認回應是 created、不是 skipped：

1. **#319 舊系列**：`create_event` 建一個開始於約六年前、不設結束的每週系列 → 用 `--cli` 刪掉一個
   未來兩週內的場次（span `this`），再用 `--cli` 改另一個未來兩週內的場次的標題（span `this`，它要留在視窗內；兩個寫入都不進 session
   的 undo stack）→ session：`delete_event` span `all` → `undo`：回應說 1 個場次維持刪除、1 個編輯過的場次
   以一次性事件回來，視窗起訖約為刪除前三年到一年後，並說系列在視窗前後都有場次；`list_events` 讀回：
   被刪的那天沒有場次，被改的那天只有一個（一次性事件，改過的標題）。修正前的 binary 會兩個都依規則回來。
2. **#321 同名的另一個系列**：同一拋棄式日曆建同標題的每週系列 A，再建 B，B 的開始比 A 早一週（S - 7 天，
   之後的場次與 A 同時）；`create_event` 會把 30 秒內同標題同開始的事件當成重複而略過，所以 B 不可與 A 同一個
   開始時間，**確認 B 的回應是 created、不是 skipped** → `delete_event` 刪 A 的第二個場次（span `this`）→ `undo`：
   要寫回一次性事件（修正前回「already restored by its series」、什麼都沒寫）；`list_events` 讀回那個時間有 B 的
   場次與一次性事件各一個。
3. **#321 先 undo 整個系列，再 undo 單一場次（例外擷取到的形狀）**：建每週 ×4 系列 → 刪第三場（span `this`）→
   `delete_event` span `all` → `undo`（系列回來、第三場維持刪除）→ `undo`：第三場以一次性事件回來；讀回第三場那天
   只有一個事件。
4. **#321 由重建系列的新 id 擋下重複（id 比對的佔用分支，唯一能在裝置上走到的形狀）**：建一個開始於約六年前、
   不設結束的每週系列 → session：`delete_event` span `this` 刪掉一個約五年前的場次（它的時段落在
   [刪除 - 1094 天, 刪除 + 366 天) 與其前後一年之外，整個系列刪除時不會列到）→ `delete_event` span `all` →
   `undo`（系列依規則回來，那個五年前的時段也回來）→ `undo`：回應是「already restored by its series」、什麼都
   沒寫；讀回那天只有重建系列的一個場次。記下這次 `undo` 的耗時（它會列出時段前後兩年的行事曆）。
5. **#321 被搬走的場次（第 4 步的變形）**：同第 4 步，但在最後一個 `undo` 之前，用 `--cli` 的 `update_event`
   （重建系列的 id、那天的 `occurrence_date`、span `this`）把那個場次改到三天後 → session 的 `list_events` 先確認
   那個場次確實在三天後（session 看得到這次搬移；看不到就停下來，這一步不算數）→ session `undo`：回應是
   「already restored by its series」、什麼都沒寫；讀回原本那天沒有事件、三天後只有被搬走的那一個場次。
6. **#321 finding 22（rule-less `.deleteEvent` 的防護）**：建一個每週、**有結束日**的系列（自己的標題），開始於刪除前約
   1750 天、結束於刪除後約 30 天（全長約 1780 天；不設結束的系列過不了 #416 的檢查，那一列一定被拒絕）→ 用 `--cli`
   改它開始後約 200 天的一個場次的標題（span `this`）。這個時段在「結束日 - 1460 天」之前，所以在新的視窗之外、
   在 #319 之前的視窗之內 → session：`delete_events_batch` 的 `event_ids` 帶 `[那個場次自己的 id（含 /RID=）, 系列 id]`、
   span `all`（兩列都要 deleted）→ `undo`。
   - 新 binary：系列依規則回來、那個時段也回來，場次自己的紀錄找到系列已佔住它，批次訊息說那個編輯過的場次沒寫入、
     它的編輯沒有回來；讀回那天一個事件（系列依規則的場次，原標題）。
   - v1.23.0：系列的擷取把那個時段算成單獨刪除，場次的紀錄寫回一次性事件（改過的標題）；讀回那天也是一個事件。
   兩版那天的事件數相同，所以這一步**以回應文字**區分兩版；兩個回應都記下來（並記下那天事件的標題）。新 binary 在這個
   形狀會失去那次編輯：有結束日、開始超過三年的系列以舊的例外換刪除後一年的涵蓋，是設計上的取捨（CHANGELOG）。
   這條防護路徑另有單元測試（`SeriesExceptionsUndoTests`、`UndoBatchRestoreTests`），本步是它唯一的裝置檢查。
7. **#319 多個星期幾的次數規則**：建一個開始於約十二年前、每週一三五、共 450 次的系列 → 用 `--cli` 刪掉它的
   第 100 個場次（span `this`）→ session：`delete_event` span `all` → `undo`：回應說 1 個場次維持刪除，讀回該天
   沒有場次。對照：PR #494 第一輪的 binary（branch 上的 commit `8648c70` build 出來的，上界按 450 週算）回應會說依規則
   重建；#319 之前的 binary（v1.23.0）也會套用例外（它的視窗從第一個場次起，涵蓋整個系列）。
8. **split move**：`move_events_batch` span `this` 把每週系列的一個場次移到另一個拋棄式日曆 → `undo`：場次以一次性
   事件回到原日曆、複本被移除（與 #466 相同；#321 只改了防護的比對方式）。
9. **split move 的時段已被佔用（PR #494 第五輪）**：建一個開始於約六年前、不設結束的每週系列（自己的標題）→ session：
   `move_events_batch` span `this`、`occurrence_date` 為約五年前的一天，把那個場次移到另一個拋棄式日曆 B →
   `delete_event` span `all`（系列）→ `undo`（系列依規則回來，那個五年前的時段也回來）→ `undo`（搬移）：回應說
   「was not recreated in its original calendar: its series already holds its original slot there」，複本留在 B、沒有
   被查找或移除。變形：另建一個這樣的系列，搬移前先用 `--cli` 的 `update_event` span `this` 改那個場次的標題，其餘
   相同 → 最後的 `undo` 回應說「the copy the move made (id …) is the only version with that edit」。
10. **兩個紀錄視窗重疊處的場次只取一次（#527，還沒做過）**：
    **先記錄是哪個 binary。** #527 不改變任何回應，沒有欄位或文字分得出它，所以這一步在 #319 之後的任何 binary 上都會通過；〈鐵律〉的行為探測
    只能確認 session 是 #319／#321 之後的版本。要把結果記在 #527 名下，先記下 `~/bin/CheICalMCP --version` 與 `cat ~/bin/.CheICalMCP.version`
    （〈Wrapper failure-cache 坑〉一節的兩個指令），確認是含 #527 的版本；再確認 session 的 server process 是在這個檔案換上之後才啟動的
    （同一節：換完檔案後，已在跑的 process 仍是舊 binary）：用 `pgrep -fl CheICalMCP` 找出路徑在 `~/bin` 的那個 process，它的啟動時間
    （`ps -o lstart= -p <pid>`）要晚於 `~/bin/CheICalMCP` 的修改時間。對不上就重啟後重做；沒有這兩項紀錄的結果不記在 #527 名下。
    **步驟。** 用 `--cli` 建一個開始於約四年半前、每週一次（只在一個星期幾）、`occurrence_count: 300` 的系列
    （自己的標題，例如「#527 step 10」；它約一年多後結束）。這個形狀的紀錄有兩個視窗：刪除前 1094 天起的 1460 天，以及第一場前一天起的 1460 天，
    兩者從刪除前約三年重疊到刪除前約半年（`SeriesDeleteWindowTests.testAWeeklyCountBegunFourToFiveAndAHalfYearsBeforeTheDeleteRecordsTwoOverlappingWindows`
    對這個形狀呼叫 `capture`；整條路徑在記憶體內的 store 上跑過，`SeriesExceptionsUndoTests.testAWeeklyCountBegunFourAndAHalfYearsAgoRestoresItsExceptionsInTheOverlapOnce`）。
    用 `--cli` 刪掉約兩年前的一個場次（span `this`），再用 `--cli` 改它兩週後那個場次的標題（span `this`）；兩個寫入都不進 session 的 undo stack →
    session 的 `list_events`（只列這個拋棄式日曆，範圍含那兩天）先確認 session 看得到這兩個寫入：被刪的那天沒有場次，被改的那個場次是新標題
    （看不到就停下來，這一步不算數：跨 process 的寫入沒傳到長駐 process 的 store，見本節第 5 步與 #287、#511 的同一個檢查）→
    session：`delete_event` span `all`（系列 id）→ `undo`：回應說 1 個場次維持刪除、1 個編輯過的場次以一次性事件回來，並列出兩個視窗
    （兩段「from … up to …」以「, and」相接）→ 用 `--cli` 的 `list_events` 讀回刪除前約三年到約半年（只列這個拋棄式日曆）：被刪的那天沒有場次，
    被改的那天只有一個事件（一次性事件，改過的標題），其餘每週各一個場次、沒有重複。
    **非預期的結果各自代表什麼**（從 `SeriesExceptionsUndo.restore`、`surplusSlots`、`ExclusionExecutor.run` 與 `SeriesExceptionsRestorer.restore` 追的）：
    - **重疊處的場次被取了兩次**（這個分支錯了）只有兩種結果：`undo` 以「could not remove the occurrence on …」拒絕（同一個場次的第二次移除失敗，
      重建的系列被刪掉，紀錄留著可以重試），或回應說 2 個場次維持刪除（第二次移除沒有報錯）。兩種情況下「以一次性事件回來」都還是 1 個。
    - 「could not remove」也可能是 EventKit 自己的刪除失敗，訊息括號裡的代碼（`eventkit_error_N` 之類）分不出是哪一種。先照訊息重試一次 `undo`：
      重試通過就是暫時的失敗，記下來，不歸到這個分支。重試仍被拒絕，而且兩次訊息裡的日期都是被刪或被改的那兩天之一（都在重疊區），才回報到 #527，
      附上兩次的訊息；日期是別的日子時，記下來回報，不判定。
    - **維持刪除是 0 個，或一次性事件是 0 個**：重複取用不會讓數字變少，所以不歸到這個分支。前面那次 session 的 `list_events` 沒做、或做了但
      看不到 `--cli` 的寫入時，就是 session 的 `delete_event` 擷取例外時沒有看到那個刪除或修改，這一步不算數。那次檢查通過了卻仍出現 0 個，
      原因不明：記下完整回應與那次 `list_events` 的結果回報，不判定。
    - **「Restored from the series rules alone」**有兩種，都不是重複取用造成的（重複取用只讓重建系列的清單多出重複項，不會讓紀錄的時段找不到）。
      後面接「because its exceptions were not checked when it was deleted」：刪除時沒有擷取到例外。後面接「the recorded exceptions did not match the
      occurrences of the recreated series」：紀錄的某個時段在 undo 當下列出的重建系列裡找不到。兩種都記下完整訊息回報，不判定。
    - **其他數字**（例如維持刪除 3 個以上，或一次性事件 2 個）：記下來回報，不判定。
    - **回應只列一個視窗**：這個形狀在裝置上沒有記到兩個視窗（例如來源把次數規則讀成結束日），這一步不算數；記下 `list_events` 讀到的規則，回報到 #527。

另外記錄、不算通過條件的：在 Google（或其他存檔後會換 id 的來源）上做第 4 步時，若重建系列存檔後 id 變了，
第 4 步會寫出第二個事件（已知限制，CHANGELOG 的 Not covered）；有大量事件的拋棄式日曆時，做一次刪掉約 20 個
場次的 `delete_events_batch`（span `this`）再 `undo`，記下耗時。結果記在 #319 與 #321。結束後刪掉拋棄式日曆，
隔一分鐘再 `list_calendars` 一次確認沒有殘留。

## Release gate：timed → all-day 只帶 start_time 的天數（#374）

#374 的規則（只帶 `start_time` 把 timed 事件改成 all-day 時，保留 timed 範圍碰到的天數）只有
`AllDayRange.planUpdate` 的單元測試；寫入的是 #364 裝置檢查已涵蓋的 normalized all-day pair，
所以這是確認、不是新的前提。**出 #374 的那個版本打 tag 之前**，用剛 build 的 binary 的 `--cli`
（stateless，見上表），只在名稱含 `#374` 的拋棄式日曆上：

1. 建一個 timed 事件 `22:00` 到隔天 `02:00`；
2. `update_event` 帶 `all_day: true, start_time: <某個日期>`（不帶 `end_time`）；
3. `list_events` 讀回：是兩天的 all-day 事件（第一天 `00:00` 到第二天 `23:59:59`）。

結果記在 #374。結束後刪掉拋棄式日曆。

## Release gate：find_duplicate_events（#437）

兩項 PR #440 在開發時沒有量：`create_calendar` 只能建在預設來源，所以兩個帳號同名要手動建；沒給
`calendar_names` 的讀取會碰真實行事曆，所以由使用者本人做，只比數字，不讀事件內容。**出 #437 的那個版本
打 tag 之前**：

1. **兩個帳號同名**（有第二個來源時）：先用 `create_calendar` 在預設來源建拋棄式日曆（名稱含 `#437`），再由使用者在 Calendar.app 於第二個來源
   手動建同名的一個（順序反過來時 `create_calendar` 會回 `skipped`）。用 `list_calendars` 在本機找出兩個的 `id`，兩邊各用 `create_event` 帶 `calendar_id` 建同標題同時間的事件 →
   `find_duplicate_events` 的 `calendar_names` 只給那個名稱：`duplicate_count` 是 1，`calendars_checked`
   列出 `<名稱> (<來源>)` 兩筆，配對兩邊的 `calendar_source` 不同。
2. **沒給名稱**（使用者本人做，代理不要跑）：用舊版與新版 binary 對同一個範圍各呼叫一次、都不給
   `calendar_names`，比較 `duplicate_count`，兩者要相同。再核對 `calendars_checked` 的長度等於
   `list_calendars` 回傳的事件行事曆數。
   - 舊版回應的 `calendars_checked` 是 `all calendars`，這裡只比 `duplicate_count`。
   - 不同代表 `calendars: nil` 改成明列全部行事曆之後讀到的範圍變了，要回報。

結果記在 #437。結束後刪掉拋棄式日曆（第二個來源的那個也要手動刪）。做完後把 README 與 CHANGELOG 的
「沒有在裝置上跑過」改成量到的結果。

## Release gate：第 n 週規則移動開始日（#454）

工具寫不出第 n 週規則，所以 PR #462 只讀過程式，沒有跑過。**出 #454 的那個版本打 tag 之前**，由使用者在
Calendar.app 建名稱含 `#454` 的拋棄式日曆與一個「每月第一個週一」的事件，再用剛 build 的 binary 的 `--cli`：

1. span `all`，`start_time` 放在某個週四：要被拒絕，訊息說到行事曆 App 改，不提 `recurrence`。
2. span `all`，`start_time` 放在同一天的另一個時間：要成功，場次還是每月第一個週一。
3. span `all`，`start_time` 放在第二個週一：目前會放行，記下 store 怎麼處理規則。
4. 改成「每月最後一個工作日」（`setPositions`），span `all`，`start_time` 放在某個週六：要被拒絕，訊息同第 1 步。
   週一到週五的起始日都在規則的星期裡，會放行（同第 3 步），記下 store 怎麼處理規則。
5. 第 1 步的系列，span `all` 帶 `recurrence`（`monthly`、`days_of_week: [2]`、`end_date`）、不改起始日：目前會放行，
   規則變成每個週一（第 n 週無法用 `recurrence` 寫出），記下讀回的場次。這不是 regression，但不要在真實系列上這樣結束一個
   第 n 週系列。

結果記在 #454。結束後刪掉拋棄式日曆。

## Release gate：update_event 存檔失敗後的 rollback（#373）

#373 verify 讓 `updateEvent` 在 `eventStore.save` 丟錯時先 `event.rollback()` 再回傳錯誤；這只有
原始碼結構測試（`UpdateEventRefusalOrderTests.testAFailedSaveRollsTheEventBack`）。#274 的探測（2026-11-06）量過
commit 失敗：有沒有 `rollback()` 都不會落地，它只清 `hasChanges`。下面這步量的是 session MCP 上的另一種失敗（唯讀日曆）。這是 stateful 的（同一個 server process 內的下一次
寫入），所以**出 #373 這個修正的版本打 tag 之前**，在重啟後的 session MCP 上（行為探測確認是新 binary
之後），只用名稱含 `#373` 的拋棄式日曆：

1. 在拋棄式日曆建一個一次性事件；
2. 對它做一次 EventKit 會拒絕的 `update_event`（例如帶新標題，加上 `calendar_name` 指向一個唯讀日曆，
   像訂閱的節日日曆），確認回傳錯誤；
3. 在同一個 session 對同一個事件做一次只改 `notes` 的 `update_event`；
4. `list_events` 讀回：標題仍是原本的標題、仍在拋棄式日曆，只有 notes 改了。

結果記在 #373 與 #274。結束後刪掉拋棄式日曆。

## Release gate：提醒事項的相對鬧鐘與它的 undo（#333）

#333 的 `alarms_minutes_offsets` 只有純函式與 handler 的單元測試；寫進 EventKit 後的讀回只在 `--cli`
上看過，update-undo 是 stateful，`--cli` 走不到（見上表）。**出 #333 的那個版本打 tag 之前**，在重啟後的
session MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#333` 的拋棄式清單：

1. `create_reminder` 帶時間的到期日、`location_trigger` 與 `alarms_minutes_offsets: [15]` → `list_reminders`
   讀回 `minutes_before: 15` 與 `location_trigger`；
2. `update_reminder` 只帶 `alarms_minutes_offsets: [60]` → 讀回只有 60，`location_trigger` 還在 →
   `undo` → 讀回 15，`location_trigger` 還在；
3. `update_reminder` 帶 `alarms_minutes_offsets: []` → 相對鬧鐘清空，`location_trigger` 還在；
4. 純日期提醒帶 `alarms_minutes_offsets: [240]` → 拒絕、什麼都沒寫。
5. 建立帶時間到期日與 `[15]` 的提醒 → 等至少 60 秒、什麼都不改 → `undo` 要刪掉它（#236 的 post-state guard
   比對 `relativeOffset`；以 `alarms` 拒絕就是同步後 offset 變了，要回報）。
6. 循環提醒（每週）帶時間到期日與 `[15]` → `complete_reminder` → `list_reminders`（`filter: all`）找下一個場次：
   同標題、`is_completed: false` 的那一筆（完成的那一筆會變成另一個 id），確認它的到期日剛好晚一週、時間相同，
   再看它的 `alarms` 仍是 `minutes_before: 15`（「鬧鐘跟著每一次重複移動」目前只是 EventKit 的預期語意）。

7. `alarms_note` 的數目：建帶時間到期日與 `[15]` 的提醒 → `update_reminder` 帶 `clear_due_date: true`（不帶
   `alarms_minutes_offsets`）→ 回應的 `alarms_note` 說留下 1 個，與 `list_reminders` 讀回的 `alarms` 相符（這條路徑
   存檔後不重讀，數目是記憶體裡的值）。再建一個，用只給日期的 `due_date` 做一次，同樣比對。

**需要使用者在場的兩步**（`--cli` 與 stdio 看不到，不可用 AppleScript 代替）：

8. 這一步用自己的提醒（第 1 步的提醒在第 3 步已清掉相對鬧鐘、第 5 步的會被 undo 刪掉，都不能用）：
   `create_reminder` 帶**至少一天後**的時間到期日與 `[15]`（遠的到期日，它的鬧鐘才不會在第 9 步等待時響起被算錯；
   看完就刪掉它），回應的 `alarms_note` 有 #433 的說明，`list_reminders` 讀回到期時間不變、`minutes_before: 15` →
   打開 Reminders.app 看列表：顯示「到期減 15 分鐘」是**已知行為，記錄下來、不算失敗**（#433：2026-11-05 量的 14 列裡，
   顯示到期時間的列都沒有早於到期的鬧鐘；這 14 列都沒有檢查通知）。失敗條件是 `list_reminders` 讀回的到期時間變了。
   列表改成顯示到期時間的話也要回報：行為變了，`alarms_note`、tool description 與 README 都要跟著改。
   再建下面幾筆，到期時間相同（`[1440]` 那筆要**至少兩天後**，否則它的鬧鐘會落在第 9 步等待時）、**標題要不同**
   （同標題同到期會被當成重複略過），逐筆看列表，記錄顯示的時間，看完全部刪掉再做第 9 步：
   - `[-15]`：有 note，列表顯示到期加 15 分鐘（量過，已知行為）；
   - `[15, -15]`：有 note，推得列表顯示到期減 15 分鐘，沒量過；
   - `[-15, -60]`：有 note，推得列表顯示到期加 15 分鐘，沒量過；
   - `[0, -15]`：沒有 note。**這一列決定 `listShowsAlarmTime` 的條件**：量到的列分不出它顯示到期時間還是到期加 15
     分鐘。顯示的不是到期時間，就要回報：規則會變成「最早且不在到期時間上的鬧鐘」，凡是到期時間有鬧鐘、又有更晚鬧鐘的
     形狀都要改（`[-15]` 加到期時間的絕對鬧鐘、`[0]` 加較晚的絕對鬧鐘也在內），不只 `[0, ...]`；
   - `[1440]`：跨到前一天，有 note，記錄列表的日期，以及它出現在哪個智慧清單（沒量過）。
   絕對鬧鐘與相對鬧鐘並存的三個形狀都是推得的，14 列沒有量過，工具也寫不出絕對鬧鐘：
   - `[-15]` 加到期時間的絕對鬧鐘：沒有 note（`listShowsAlarmTime` 把絕對鬧鐘算進去），推得列表還是到期時間；
   - `[15]` 加更早的絕對鬧鐘：有 note，推得列表顯示那個絕對鬧鐘的時間；
   - `[0]` 加更早的絕對鬧鐘：有 note，推得同上。
   這三個形狀要用未 commit 的本機探針寫絕對鬧鐘（#433 的量測就是這樣做的）；沒有探針時記成沒驗，不算通過。
   不要用帶 Early Reminder 的提醒代替：列表結果不同時分不出是哪一個造成的。
   Early Reminder 另外看（手動，#433 只看過一筆，沒有對照組）：同一拋棄式清單手動建兩筆帶時間的提醒，一筆有 Early
   Reminder、一筆沒有，比較 `list_reminders` 讀回；再對有 Early Reminder 的提醒分別做 `due_date`、以及同一次呼叫帶
   `due_date` 與 `realign_to_due`（這兩條路徑才會重寫絕對鬧鐘；單獨帶 `realign_to_due` 時鬧鐘已在到期時間，不會重寫，
   `alarms_minutes_offsets` 也不碰它），回 App 看 Early Reminder 還在不在。
   只帶 `due_date` 改期一筆帶 `[15]` 的提醒 → 回應有 `alarms_note`；只改標題 → 沒有。
9. 建一個到期在幾分鐘後、帶 `[2]` 的提醒，等到它的通知：要在到期前 2 分鐘出現一次，記下橫幅顯示的時間。
   **第一個橫幅出現後就關掉它**，再等到到期時間：2026-11-05 第一個橫幅還在畫面上，到期時有沒有第二個通知沒有量到。
   到期時有或沒有通知都**記錄下來、不算失敗**，兩邊的文字（`alarmDisplayNote`、README、CHANGELOG）都要照結果改；
   這一步要驗的只是那個提前 2 分鐘的相對鬧鐘有沒有響，到期前 2 分鐘沒有通知才算失敗。

結果記在 #333。結束後刪掉拋棄式清單，用 `list_calendars` 確認。

## Release gate：完成重複提醒後 store 加上的 0 分鐘鬧鐘（#423）

#423 的回報只有純函式、記憶體內與 handler 的測試，另外在 `--cli` 上看過。重讀時發現場次已經變了（`alarms_read_back:
false`）這條路只有單元測試，`--cli` 造不出來。**出 #423 的那個版本打 tag 之前**，用剛
build 的 binary 的 `--cli`，只在名稱含 `#423` 的拋棄式清單：

1. 建每週重複、帶位置提醒與 `[15]` 的提醒 → `complete_reminder` → 回應的 `next_occurrence.alarms_minutes_offsets` 是
   `[15, 0]`、有 `alarms_note`；`list_reminders` 讀回下一個場次一致；
2. 同樣但不帶位置提醒 → 回應 `[15]`、沒有 `alarms_note`。
3. 其他形狀，每個都帶位置提醒（2026-11-05 量過，記錄有沒有變）：`end_date`、date-only、daily、monthly、yearly 都是
   `confirmed`、沒有 `alarms_read_back: false`、有 `alarms_note`；每週加 `occurrence_count: 3` 也是 `confirmed`
   （#429），`next_occurrence` 的 rollover 把 count 減一，最後一個場次原地完成，是 `unknown`（`successor_not_observed`）。
   出現 `alarms_read_back: false` 就是重讀比對擋掉了正常 rollover，要回報；`occurrence_count` 的提醒出現
   `recurrence_unverified`，就是 rollover 改了 count 減一以外的東西（只在 iCloud 量過），也要回報。
4. 移除再完成：第 1 步之後用 `update_reminder` 把清單改成 `[15]`（只帶位置時用 `[]`）→ 再 `complete_reminder` →
   回應沒有 `alarms_note`、`list_reminders` 讀回的下一個場次沒有 0 分鐘鬧鐘（2026-11-05 量過三筆，之後一到兩次完成都沒有加回來）。
5. **長駐 process**（`--cli` 每次都是新 store，證明不了這一步）：在重啟後的 session MCP 上，先用行為探測確認是新
   binary，同一個 session 先讀寫幾次，再完成帶位置提醒與 `[15]` 的每週提醒 → 回應是 `[15, 0]`、有 `alarms_note`、
   沒有 `alarms_read_back: false` → 用另一個 `--cli` process 讀回比對。回應是 `[15]` 或 `false` 而 `--cli` 讀到
   `[15, 0]`，就是 reload 沒有讀到 rollover 的結果。2026-11-05 用長駐 stdio server 量過八筆（完成之前分別是剛建立、
   列表、更新、等 3 秒、完成另一筆），都正確；這個 reload 不跑 `refreshSourcesIfNecessary()`。
   再加 count 系列（#429）：同一個 session 建每週、`occurrence_count: 3`、帶位置提醒與 `[15]` 的提醒，連續完成兩次 →
   兩次都是 `confirmed`、`[15, 0]`，第一次有 `alarms_note`、第二次沒有，都沒有 `alarms_read_back: false` → 第三次原地
   完成，`unknown`（`successor_not_observed`）→ 用 `--cli` 讀回，最後一筆的 `occurrence_count` 是 1。2026-11-05 用長駐
   stdio server 量過兩筆（有無位置提醒各一），都正確。

**需要使用者在場的一步**（`--cli` 與 stdio 看不到，不可用 AppleScript 代替）：

6. 建一個每週重複、帶位置提醒、到期在幾分鐘後的提醒，**位置要選離測試者很遠的地方**，否則位置提醒自己也可能
   跳通知，分不出是哪一個鬧鐘 → `complete_reminder`（下一個場次會在一週後；為了看這個鬧鐘，把下一個場次用
   `update_reminder` 的 `due_date` 改到幾分鐘後）→ 用 `list_reminders` 讀回，確認改期之後 0 分鐘鬧鐘還在；不在就
   記錄下來，這一步的通知結果不算數 → 打開 Reminders.app 看下一個場次：記錄是否顯示這個 0 分鐘鬧鐘；等到到期時間，
   記錄是否跳出通知。

結果記在 #423。結束後刪掉拋棄式清單，用 `list_calendars` 確認。

## Release gate：update_reminder 改重複規則與它的 undo（#354）

#354 的規則改寫只有純函式、記憶體內的 `apply` 與 handler 的單元測試；寫入後的讀回在 `--cli` 上看過，undo 是
stateful，`--cli` 走不到。**出 #354 的那個版本打 tag 之前**，在重啟後的 session MCP 上（行為探測確認是新 binary
之後），只用名稱含 `#354` 的拋棄式清單：

1. 建每週四、到期在週四的提醒 → `update_reminder` 帶 `recurrence`（每週五，`days_of_week: [6]`）→ 回應的
   `reminder_recurrence_rules` 是一個規則物件的陣列，`reminder_recurrence_rules[0].days_of_week` 是 `[6]`，`due` 仍是
   週四、有 `recurrence_note`、`id_changed: false` → `undo` → `list_reminders` 讀回每週四；
2. 同樣的提醒 `clear_recurrence: true` → 讀回 `has_recurrence: false`、到期日不變 → `undo` → 讀回每週四；
3. 單次提醒加上規則 → `undo` → 讀回單次；
4. 重複提醒 `clear_due_date: true` → 拒絕、什麼都沒寫；再同時帶 `clear_recurrence: true` → 變成沒有到期日的單次提醒
   → `undo` → 讀回每週四、到期日回來；
5. 改成每週五後等至少 60 秒、什麼都不改 → `undo` 要成功（post-state guard 比對規則；以 `recurrence` 拒絕就是同步
   後規則的讀回變了，要回報）。再做一次子步驟：**純日期**到期日的提醒，`recurrence` 帶 `end_date` → 等至少 60 秒 →
   `undo` 要成功（純日期提醒的規則結束日現在按日比對；若仍以 `recurrence` 拒絕，記下讀回的 `end_date`）。
6. 其他形狀，各做一次並 `complete_reminder`，用 `list_reminders`（`filter: all`）找同標題、未完成的下一筆，記下它的
   到期日（「完成後照規則重複」只量過每週、`interval` 1、只有一個 `days_of_week`、沒有 end 或 count 的規則）：(a) 每週但不帶 `days_of_week`；(b) 每月帶
   `days_of_month`（到期日不在那天）；(c) 單次提醒加上每週規則（到期日不在規則的星期）。

**需要使用者在場的一步**（`--cli` 與 stdio 看不到，不可用 AppleScript 代替）：

7. 打開 Reminders.app 看第 1 步改成每週五、到期仍在週四的提醒（undo 之前）：記錄它顯示的日期與重複設定。

結果記在 #354。結束後刪掉拋棄式清單，用 `list_calendars` 確認。

## Release gate：move by copy 的 undo（#466）

#466 的 undo（先還原原事件、副本找得到又沒被改過才移除）只有純函式與原始碼結構測試，加上單一 stdio process
的裝置檢查（iCloud）。undo 是 stateful，`--cli` 走不到。這一節是 tag 之前**必須**做完的步驟（PR #474 round 2 的
verify 把 session MCP 端到端檢查列為缺口），沒做完不能 tag。**出 #466 的那個版本打 tag 之前**，在重啟後的 session
MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#466` 的拋棄式日曆 A、B，系列用 `--cli` 建：

1. 每週 3 次的系列在 A → session：`move_events_batch` span `this` 把第二個場次搬到 B（`method: split`）→ `undo`：
   原場次以一次性事件回到 A（訊息有 new ID），B 的副本被移除；
2. 同上，但搬移後等至少 60 秒、什麼都不改 → `undo`：副本被移除（以 `changed` 留下副本，就是有欄位在同步後自己變了，
   記下欄位、回報；原事件仍要回來）。再做一次，副本帶 location、email 或 sound 鬧鐘，以及全天事件；
3. 搬移後用 `--cli` 改副本的標題 → `undo`：原事件回來，副本留在 B，訊息列出 `title`；
4. 搬移後用 `--cli` 刪掉副本 → `undo`：原事件回來，訊息說副本找不到；
5. 有第二個帳號時，把 B 換成另一個帳號的拋棄式日曆，重做第 1、2 步。
6. 搬移後用 `--cli` 把副本改到第三個拋棄式日曆 C → `undo`：原事件回來，訊息列出 `calendar`，不說副本在 B；
   搬移後刪掉 A → `undo`：以「the move of an event」與「the copy the move made stays in the calendar it was moved to,
   if it is still there」拒絕，什麼都沒寫，`discard_id` 移除。
7. 同名系列佔住時段（#285 的 `seriesHoldsSlot` 不比對系列 id）：在第三個拋棄式日曆建同標題、同時間的每週系列，用
   `--cli` 的 `move_events_batch` span `all` 搬進 A（同一日曆內 `create_event` 會回既有系列，造不出第二個）→ split →
   `undo`：原場次不重建、副本留在 B，訊息說「was not recreated」與「kept」。2026-11-08 在單一 stdio process 量過。
8. 搬移後在 Calendar.app 替副本加受邀者 → `undo`：原事件回來，副本留下，訊息說「has attendees now」（沒有量過；
   `--cli` 加不了受邀者）。
系列自己重新佔了那個時段（整串刪除的 capture 失敗後從規則重建）也走第 7 步的路，副本同樣留下；這個形狀沒有量。
fallback copy（in-place 失敗後的複製）在裝置上誘發不了，沒有量；它與 split 走同一個紀錄與同一個 undo arm。

結果記在 #466。結束後刪掉拋棄式日曆，用 `list_calendars` 確認。

## Release gate：create_reminder fallback 第二次存檔失敗後的 rollback（#308）

#308 讓 timed `create_reminder`（與 `create_reminders_batch` 的 timed 列）存檔後讀回；讀回時 due
掉了時間或時區，就跑 #237 fallback，把這筆**已經存進 store** 的提醒事項再存一次，失敗時呼叫
`reminder.rollback()`、回報 `aligned: false`。單元測試（`ReminderCreateWriteTests`）只看得到
`rollback` 有被呼叫。#274 的探測（2026-11-06）已回答：`EKObject.rollback()` **不會**丟掉已在 store 的
提醒事項上待存的改動，下一次存檔仍會寫入（見 `ExistingReminderSave`，那裡也寫了為什麼不用
`EKEventStore.reset()`）。所以這次 fallback 存檔失敗時，改動可能隨下一次存檔落地。

前提是要有一個「存檔後會丟掉 due 時區」的來源；iCloud 會保住時區（2026-11-05 實測，timed create
讀回 `aligned: true`），所以在 iCloud 上 fallback 根本不會跑，這一步無法在 iCloud 誘發。**出 #308
的那個版本打 tag 之前**：

1. 若手邊有已知會丟時區的來源（#237 的紀錄只確認 iCloud 與 Exchange 會保住），在該來源名稱含
   `#308` 的拋棄式清單上做 timed `create_reminder`，記下 `date_sync`；看 stderr 有沒有
   `create_reminder: the saved due date read back without its time or zone` 這行。
2. 沒有這樣的來源時，這一步不能在裝置上做，fallback 這條路徑上的失敗沒有誘發過，release note 照 CHANGELOG 的寫法說明。

結果記在 #308。結束後刪掉拋棄式清單。

## Release gate：首場被刪除的系列，經 stand-in 的 delete / update 之 undo（#335）

#335 的 items 3、4 只在單一 stdio process 驗過（2026-11-01 與 2026-11-05，iCloud）。**下一個 tag 之前**，
在重啟後的 session MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#335` 的拋棄式日曆，系列的建立與
刪第一個場次都用 `--cli` 做（不進 session 的 undo stack）：

1. 每週 5 次的系列 → `--cli` 刪第一個場次（span `this`）→ session：`delete_event` 用 bare id、span `future`、
   `occurrence_date` 為 stand-in 的日期 → `undo`：新 id、同一行事曆、剩下的 4 個日期都回來，不多一個；
2. 同上，改用 span `all`；
3. 同上的系列 → session：`update_event` span `this` 改一個較晚場次的標題 → `undo`：以「Undo does not restore
   updates that touched a recurring event」拒絕，紀錄被丟棄，什麼都沒寫。

整串搬移（item 2）的 undo 見上方第 10 步（#369）。結果記在 #335。結束後刪掉拋棄式日曆。

## Release gate：delete_calendar 的 require_empty（#328）

#328 的空檢查（`CalendarEmptiness`、`CountingEventStore`）的純邏輯有單元測試，但「EventKit 對空清單回 `[]`、
讀不到才回 nil」「本機 EventKit 資料裡看得到 150 年前後的事件」這些前提只能在裝置上確認。這是 stateless 的，
**出 #328 的那個版本打 tag 之前**，用剛 build 的 binary 的 `--cli`（見上表；不用 AppleScript），只在名稱含
`#328` 的拋棄式日曆與清單上：

1. 空清單：`delete_calendar` 帶 `require_empty: true` → 刪除，回 `checked_empty: true`、`reminders_found: 0`。
2. 空日曆：同上 → 刪除，回 `searched_from` / `searched_to`；記下整個呼叫的時間（PR #413 時中位數約 0.24–0.31 s）。
3. 只有一筆已完成提醒的清單 → 拒絕（`holds 1 reminder(s), completed ones included`），清單還在。
4. 只在 2150 年與 1850 年各有一個事件的日曆 → 拒絕，日曆與兩個事件都還在（另一次 `--cli` 讀回）。
5. 不帶 `require_empty`、日曆裡有事件 → 照舊刪除，回 `{action, id}`。

結果記在 #328。結束後刪掉拋棄式日曆與清單，用 `list_calendars` 確認沒有名稱含 `#328` 的殘留。

## Release gate：自然的 re-exec（#361）

#361 的 stderr 行與 sentinel 記錄只在 forced 路徑上看過：開發機的 host 有完整授權，會保留自己的 grant，自然的 re-exec
不會發生。`testDefault_followsTheHostsAuthorizationStatus` 依 oracle 斷言，所以也要在沒有授權的 host 上才走得到。

**不要動 TCC 去製造這個環境**：撤銷或重設授權要使用者在場，留給 #382。在一個本來就沒有完整授權的 host 底下：

1. 啟動 server：stderr 有一行 `re-executing so macOS checks CheICalMCP's own Calendar and Reminders grant: <host> had Calendar …, Reminders …`。
2. 同一個 host 底下跑 `--print-tcc-path`：有 `CHE_ICAL_MCP_DISCLAIMED says this process re-executed at start (hostGrantUnusable): …`。
3. 從另一個有完整授權的 host 跑 `--print-tcc-path`：沒有這一行。它只回報自己那次啟動，不回報 server 的。

結果記在 #361。

## Release gate：event lookup raise（#288）

#288 的 `CheICalEventWithIdentifier` 只有 raise 從 Objective-C 來的單元測試（`CheICalRaisingEventStore`，debug build）。
raise 穿過 EventKit 之後 store 還能不能用、undo history 在不在，要在常駐 process 上才量得到，`--cli` 結構上驗不了
（見上表）。測試時種類檢查擋在前面，權限都給時走不到這個呼叫，所以要在本機暫時關掉（不 commit），用 **release build**
（出貨的 optimization level），arm64，單一 stdio process，每次呼叫設 timeout，只用名稱含 `#288` 的拋棄式日曆與清單：

1. 建提醒事項，再建事件，留下一筆 undo 紀錄。
2. 用提醒事項的 id 呼叫 `update_event` 兩次：都回查詢失敗（may still exist、不要重建），process 活著。
3. `undo`：刪掉第 1 步的事件。
4. `create_event` 再 `update_event`，走一次 save。
5. `update_reminder` 那筆提醒事項：讀得到，仍是提醒事項。
6. 迴圈 raise 約 1000 次：沒有 hang。記憶體和同樣次數、不會 raise 的 not-found 對照（2026-11-06：每個 raise 約 6 KB，
   不回收，不 raise 時持平；這是 EventKit frame 裡的物件，修不了，只要沒有明顯變大就算過）。
7. 結束 process，用新 process 列出：沒有多出事件，提醒事項不變。stdio 有 read-after-write 問題，跨 process 的讀取放在結尾。

2026-11-06 已在 iCloud 做過第 1 到 7 步（release、arm64），結果記在 #288。**沒做，出版前要補**：

- **x86_64 slice**（Rosetta 或 Intel Mac）：同樣步驟跑一次。
- **Reminders 權限真的被拒絕，以及 `calendarItem(withIdentifier:)` 在那個狀態下回傳什麼**：見 #382 的留言，由使用者撤銷權限後在場執行，
  種類檢查不用關。`calendarItem` 沒有被包住，raise 的話 process 仍會結束。

結果記在 #288。結束後刪掉拋棄式日曆與清單。

## Release gate：場次自己的 id 上的 span all（#416）

#416 的拒絕只在 iCloud 量過，判斷靠 `isDetached` 或 id 裡的 `/RID=`，以及從 `/RID=` 前面那段 id 列出系列。#320 在 Google
量到這兩者可靠，Exchange 沒有量。**出 #416 的版本打 tag 之前**，用剛 build 的 binary 的 `--cli`：第 1–4 步在有 Google 或
Exchange 帳號時，在該來源名稱含 `#416` 的拋棄式日曆上做；**第 5–7 步在 iCloud 上一律要做，不以有第二個帳號為前提**。每個形狀
都用**新的系列與獨立的 title 前綴**（共用前綴會把兩個系列混在一起，2026-11-05 踩過），每週 5 場，逐場比對 title、start、
end、notes、location、alarms。

1. 一次性事件：`update_event` 與 `delete_event` 都帶 span `all`，要成功；`update_event` 帶 span `future` 也要成功。若被拒絕
   （「reported as one occurrence」），就是該來源把一次性事件回報成 detached，要回報；這個情況只有 span `this` 走得通；
2. 每週 5 次的系列，單獨改第 3 場 → 用該場次的 id 帶 span `all` 的 `update_event` 與 `delete_event`：要被拒絕，
   系列不變。若沒被拒絕，就是該來源的 `isDetached` 沒有設，要回報。再用系列 id 加第 3 場的 `occurrence_date`、span `future`
   寫 `start_time`：在單獨改過的場次有自己的 id 的來源（iCloud 量過，Google 依 #320），這個呼叫會被 #532 的訊息拒絕，
   訊息給出該場次的 id，什麼都不寫；`resolvedOccurrenceRefusal` 只會出現在單獨改過的場次沿用系列 id 的來源，
   這種來源沒有量到（Exchange 沒量）；
3. 新建一個系列，單獨改第 1 場的標題與備註、再把時間 +2h → 用第 1 場的 id：先 `delete_event` span `all`，要被拒絕；再
   `update_event` span `all` 只改 `location`：iCloud 上全部場次都有 `location`，每一場的 title、start、end、notes 都不變；
   最後 `delete_event` span `future`，整個系列刪除。該來源的 id 沒有 `/RID=` 時 span `all` 的 update 會被拒絕（列不出系列），
   這是已知限制，記下來，不算 bug；
4. 新建一個系列，第一場刪掉、第二場與第四場單獨改過（第二場改時間、第四場改標題與備註）→ 用第二場的 id 帶 span `all` 只改
   `location`：iCloud 上全部場次更新、新 id，其他欄位不變（2026-11-05）。再新建一個系列，單獨改第 3 場的標題與備註、再把時間
   +2h → 用它的 id 帶 span `future` 只改 `location`：第 1、2 場不動，第 3 場起 `location` 寫入、新 id；
5. **放行清單**（2026-11-06，iCloud，系列 10:00–11:00）：
   (a) 用第 1 場（時間 +2h）與第 3 場的 id，span `all`、`future`，`start_time`、`end_time`、`all_day`（`true` 與 `false`）、
   `timezone`、`clear_timezone`、`url`、`alarms_minutes_offsets`、`structured_location`、`calendar_name`（同帳號）、
   `clear_recurrence`：全部拒絕、系列不變；
   (b) 新值：第 1 場改標題、備註、地點、+2h，span `all` 寫 `title`、`notes`、`location`：別的場次都拿到新值，其他欄位不變，
   第 1 場保留其他自己的值；`recurrence` weekly 不帶 `days_of_week`：新規則生效，別的場次不變；第 3 場 span `future` 同樣（只改
   過標題、備註、時間，沒有自己的地點或鬧鐘時）；
   (c) 相同值：第 1 場地點 R101，span `all` 寫 R101；第 3 場 span `future`；title、notes 各一次：全部拒絕。沒有這個拒絕的 build
   回 `updated`、別的場次沒變；
   (d) 帶到新系列：第 3 場有自己的地點或鬧鐘，span `future` 只寫 `title`；第 1 場刪掉、第 2 場有自己的地點，span `all`：都拒絕。
   沒有這個拒絕的 build 上新系列帶著它的地點與鬧鐘（`url`、標題、備註、時間不會帶）。第 3 場只有自己的地點（沒有鬧鐘）時，span
   `future` 寫新的 `location`：放行。第 1 場（含移過時間 +2h 的，也含全天每週系列）span `all` 只寫 `title`：放行，地點與鬧鐘不動。全天系列的
   `/RID=` 是當地日期讀成 UTC，非 UTC 主機若當瞬間比，第 1 場會被當成已刪；再用 `TZ=America/Los_Angeles` 跑一次；
   (e) `days_of_week`：第 1 場移到週三，寫 `[週三]` 被拒絕（沒有這個拒絕的 build 在週三留下兩場），寫 `[週一]` 放行；
   (f) 系列 id、span `all`，第 3 場或第 1 場改過時的預期結果：別的場次都拿到新值，**單獨改過的場次保留改過的內容**：
   `start_time` 09:00：只改結束的場次 09:00 起、保留自己的長度；+2h 的場次留在 12:00；移到週三的場次留在週三、09:00 起。
   `end_time` 12:00：只改結束的場次不變；+2h 的場次到 14:00。`timezone`：每場位移相同，與沒有單獨改過場次的系列一樣。
   `title`、`notes`、`location`：第 3 場只改時間、第 4 場改標題與備註、第 5 場改地點：改過那一欄的場次留著自己的值，其他都拿到新值。
   `clear_timezone`：有次數上限的系列拒絕，什麼都不寫（沒有這個拒絕的 build 會少掉最後一場，沒有單獨改過場次也一樣，#455）；結束日期或沒有結束的系列放行，每場都在。
   `clear_recurrence`：剩系列第一個日期的一個事件，單獨改過的場次消失。`calendar_name`（同帳號）：全部搬走。`url`、鬧鐘、
   `structured_location`：寫到別的場次。`all_day`：系列有單獨改過的場次時拒絕，什麼都不寫；沒有這個拒絕的 build 會多一個場次（#442）。
   **#478 之後**：系列已開始（第 1 場的原時段在現在之前）時，`timezone`（與事件原本不同的時區）與 `clear_timezone` 經系列 id、span `all`
   會在寫入前被拒絕，系列不變；這是預期結果，不是 regression。上面 `timezone` 那一句描述的是舊行為，要看它，用一個還沒開始的系列（第 1 場在未來）重做；`clear_timezone` 那一句
   已照 #455 改寫（有次數上限的系列拒絕，有結束日或沒有結束的未開始系列放行），照它做；(g) 從還沒發生的下一場用 span `future` 帶 `timezone` 仍放行（#478 量過）。
   **系列 id 走到第一場（#428）**：第 1 場只改標題或結束（開始時間沒動），或第 1 場刪掉、第 2 場單獨改過時，系列 id 帶 span `all` 的
   `update_event`、`delete_event`、`delete_events_batch`（`event_ids`，含 dry run，#436）改走該場次自己的 id：見 (h)。`id` 是系列 id
   （第 1 場刪掉時是新 id），回 `occurrence_id`。span `future` 在這個形狀仍被拒絕。#436 是在 Google 帳號上量到的，那裡要再跑一次
   刪除（`create_calendar` 只建在預設來源，要手動建拋棄式日曆）。`move_events_batch` span `all` 可搬同帳號的日曆，整個
   系列搬走，要走一次；
   (g) 系列 id 加下一場的 `occurrence_date`、span `future`：`start_time`、`end_time`、`timezone`、`url`、鬧鐘、
   `structured_location` 只動後面的場次；`all_day`、`clear_recurrence`、`calendar_name` 不是（#451），訊息不給這條路；
   (h) 封閉清單（#428，iCloud，2026-11-06 量測，2026-11-08 verify r1 收窄成量過的格子）：有時間的系列、每週重複、每週至多一天，
   場次在原本的開始時間、和沒改過的場次只差在標題、備註、地點或鬧鐘，每次呼叫只帶一個欄位（或 `start_time` 加 `end_time`），
   日期只改當天的時刻（verify r2：量過的每一列都是這樣，改到別天或別的星期拒絕）。
   量過、放行的格子：`start_time`、`end_time`、`all_day: true`、鬧鐘，在第 1 場 span `all`、第 1 場刪掉時第 2 場 span `all`（`all_day: true`
   除外：verify r7 起拒絕，#471 量到這種從較後時段的存檔會掉場次）、
   第 3 場 span `future`（`all_day: true` 除外：verify r8 起拒絕，#451 的 laterOccurrenceRefusal 本來就拒絕它）、開放式系列、
   另有場次改過的系列（改過的場次保留改過的內容，`all_day` 不多出場次）；`timezone`、`url`、
   `structured_location` 只在第 1 場 span `all` 與第 3 場 span `future`，5 場、沒有其他改過的場次。鬧鐘只在場次的鬧鐘與系列相同時。
   `timezone` 在已開始的系列上由 #478 的 zoneRefusal 在內層呼叫裡拒絕（#478 合併後 2026-11-08 量過：經系列 id 與經第 1 場自己的 id，
   10 場都不變；#428 r7 自己那道拒絕因此拿掉）。在 #478 之前量到的情況（verify r7，2026-11-08：從 2026-09-07 起每週 10 場的臺北 07:30 系列
   改成 Europe/London，已發生的 10/26、11/02 變成 08:30，最後一場 11/09 不見；主物件路線同樣如此，即 #478）。從還沒發生的第 3 場用
   span `future` 經它自己的 id 寫 `timezone`（verify r9 重量，2026-11-08）：只有第 3 場改過、第 1 場沒改時放行，10 場都在、時刻不變
   （沒有跨 DST）；第 1 場也改過（#428 的形狀）時被 #428 的檢查拒絕（另有改過的場次），10 場不變。經第 1 場自己的 id 帶 span `all`：
   #478 拒絕，訊息的 span `future` 那句換成這個形狀沒有從某天起的路，10 場不變。（#478 合併時的紀錄把第一種寫成第 1 場也改過的形狀，是錯的。）未開始的系列跨 DST
   改 London：6 場都在、London 牆上時間不變，與主物件路線相同。
   第 1 場刪掉、第 2 場（已發生）改過的已開始系列，經系列 id 的同日 `start_time`、`end_time`、鬧鐘：4 場都照說的改、新 id
   （2026-11-08）。
   第 3 場 span `future` 的 `url`、`timezone` 在 2026-11-08 重量一次：第 3 場起拿到新值、新 id，第 1、2 場不動。這兩列都是還沒
   開始的系列（12/07 起）；已開始的系列：`timezone` 由 #478 的 zoneRefusal 判斷（看寫入起點的場次是否已發生），從還沒發生的場次放行；
   但在 #428 的形狀（第 1 場單獨改過）下，第 3 場自己的 id 帶 span `future` 會因另有改過的場次（第 1 場）被 #428 的檢查拒絕（見上）。`url` 照舊。
   **沒量、拒絕**：其他規則（M/W/F、每月、隔週）、全天系列、其他欄位組合、日期加 `title` 或 `recurrence`、改到別天的日期、上面沒列的格子。
   經系列 id 被拒絕時，訊息說是經系列 id、不指回系列 id。第 1 場刪掉、其餘全部改過時，系列 id 的 `delete_event` span `all` 也刪光（2026-11-08）。
   第 1 場有自己的地點或鬧鐘時 span `all` 放行、地點與鬧鐘留在第 1 場；會另起新系列時拒絕，同 (d)。`clear_timezone`、
   `clear_recurrence`、`calendar_name`、全天系列的 `all_day: false` 拒絕：在沒有這些拒絕的 build 上，分別是別的場次移位且少一場、
   回 `updated` 沒改、span `future` 搬走全部 5 場、別的場次時間不對且多一場；所以經場次 id 的 `all_day: true` 沒有路改回。
   `days_of_week` 系列，第 1 場的 id 帶別的星期的 `start_time`：weekday 拒絕。經系列 id 寫過 `start_time` 後，第 1 場的 `/RID=`
   留在原本時段（2026-11-08），之後經它的日期寫入被拒絕、`title` 照常（量過）。經系列 id 的 `delete_event` span `all`：5 場、
   開放式、第 1 場刪掉加第 2、4 場改過的開放式，刪完列七年都是 0（2026-11-08）；span `this` 只刪一場、span `future` 拒絕。
   第 1 場刪掉、第 2 場改過時，經系列 id 的 `title`、`notes`（2026-11-08）與 `location`（#416 第 4 步）放行、新 id；`recurrence`
   拒絕（verify r3：會從較後的時段另起新系列，#443 量到 count 會少）。最早改過的場次開始時間晚於下一場的時段時，系列 id 不走這條路
   （2026-11-08：第 2 場移到第 3 場之後，update 與 delete 都回 edited-before 的拒絕，什麼都沒動）。
   **已經開始的系列（#471 合併後，2026-11-08 量過）**：每週 5 場、第一場已過、第 1 場只改標題。經系列 id 的 span `all`：
   別天的 `start_time` 被 #428 的同日規則拒絕；`recurrence` 換星期（`days_of_week` 含原日）與 interval 2 被 #471 的
   startedRuleRefusal 拒絕，什麼都沒動；同一天的 `start_time`、`end_time`、`all_day: true`、`timezone`、保留樣式加 `end_date`
   的 `recurrence` 都照說的套用到每一場（含已過的那一場，日期不變）。經第 1 場自己的 id 的同日 `start_time`、`end_time`、
   `all_day: true` 也一樣。所以 #428 r4/r5 對已開始系列的拒絕拿掉，交給 #471 的檢查（它們在內層 `updateEvent` 裡、任何寫入
   之前執行，`SeriesIdRouteWiringTests` 固定這個順序）。
   **打 tag 前必做（verify r4 的 MEDIUM，仍欠）**：在重啟後的 session MCP 上，先做一筆可 undo 的操作，再做這條經系列 id 的刪除，
   第一次 `undo` 要被拒絕並丟棄刪除紀錄，第二次 `undo` 要還原先前那筆（`--cli` 走不到）；
   (i) 搬移（#426，2026-11-06，iCloud，同帳號）：第 3 場改過，用它的 id：`move_events_batch` span `this` 不帶日期、帶別的日期：拒絕，
   5 場都在原日曆；帶它自己的日期：`split`，它到目標日曆成單一事件，原日曆 4 場。span `all`：全部搬走，id 不變，在 session MCP 上
   `undo` 搬回來；span `all` 帶日期：拒絕。`copy_event` 的 `delete_original`：拒絕。`update_event` span `this` 帶同帳號的新日曆，
   經場次自己的 id、經系列 id 加 `occurrence_date`：都拒絕，帶目前的日曆放行；
   (j) Google 帳號（#435、#484；同帳號內換日曆會換 ID 的只量到 Google，iCloud 帳號內 ID 不變）。在該帳號手動建兩個拋棄式日曆
   （`create_calendar` 只建在預設來源，#437），**打 tag 前在重啟後的 session MCP 上做**，每個順序都在同一個 session 裡；
   PR #552 用長駐 stdio server 跑過同樣的順序（2026-11-14），那次不算數，session MCP 這一次仍欠：
   (j1) `create_event` → `move_events_batch` 到同帳號另一日曆（`id_changed: true`）→ `undo`：訊息帶新的 ID → `undo`：刪掉事件，
   不是 not found；
   (j2) 同上，把搬移換成 `update_event` 只帶 `calendar_name`（`id_changed: true`）→ `undo`：訊息以 `(new ID: …)` 結尾 → `undo`：
   刪掉事件，不是 not found；
   (j3) `create_event` → `update_event` 只帶 `calendar_name` → `undo` 帶那筆紀錄的 `discard_id` → `undo`：以
   「changed after this operation … (calendar)」拒絕，不是 not found，紀錄保留，`discard_id` 可移除。
   (j) 不涵蓋 `keep_later_edits` 的 undo、undo 之後的 redo、跨帳號（iCloud 與 Google 兩個方向）的換日曆與它的 undo、
   整個系列以 span `all` 換日曆（裝置格 M1、X3），以及 iCloud 帳號內 ID 不變的對照（IC1–IC3）。這五項，加上格 E（先改 `title`、
   再換日曆，較舊的那筆 update 紀錄跟著一次改寫）、格 M4（同一次呼叫帶 `title` 與 `calendar_name`），以及從系列第一場以
   span `future` 帶 `calendar_name` 的那一格（「split 不跟」的裝置證據：紀錄沒有被改寫），都只有 PR #552 的裝置執行（長駐
   stdio server，各跑一次）。最後那一格量到的是還沒修的 #551（整個系列在 Google 換了 ID，較舊的紀錄回 not found），所以不加成
   gate 的步驟；
6. `delete_events_batch` 的 `event_ids` 帶 `[系列 id, 第 1 場自己的 id]`、span `all`，第 1 場**只改標題**（開始時間沒變，這時
   系列 id 單獨呼叫時走第一場，#436）。先用 `--cli` 帶 `dry_run: true`：列出兩列、沒有拒絕。**真的刪除要在重啟後的 session MCP
   上做**（`--cli` 的 undo stack 隨 process 消失，上面的表）：回 2 succeeded、沒有剩下；接著 `undo` 一次：系列與場次都回來，
   訊息裡「一個場次留在已刪除」與實際還原的是同一個場次（這個順序的 undo 沒有在裝置上跑過）。第 1 場刪掉、第 2 場只改標題的
   形狀同樣走一次。span `this` 帶系列 id：dry run 與實際都回 `occurrence_date` 那一句；
   **#436 經第一場刪除（session MCP）**：先在 session 裡做一筆可 undo 的建立，再用 `--cli` 建一個一次性事件與一個系列、用 `--cli` 只改第 1 場的標題（都不進 session 的 undo stack）；`delete_events_batch` 的 `event_ids` 帶 [系列 id, 一次性事件]、span `all`：dry run 那一列有 `occurrence_id` 與 `undo_note`，實際回應有 `through_first_occurrence` 與 `undo_note`；`undo` 一次只把一次性事件還原、系列不回來。再用 `--cli` 建一個同形狀的系列，只帶 [系列 id]：第一次 `undo` 要被拒絕並丟棄這筆，第二次 `undo` 才還原最早那筆建立（沒在裝置上跑過）；
7. 超出掃描範圍：開始日超過五年前的每週開放式系列，單獨改最近一場 → 用它的 id 的 `update_event` span `all`、`delete_event`
   span `all`、`delete_events_batch`（含 dry run）：都拒絕、系列不變，訊息是「past what can be listed」；用系列 id 帶 span `all`
   更新 `location` 與 `start_time`，再刪除：都走得通（2026-11-06，2020 年開始的系列）。

結果記在 #416。結束後刪掉拋棄式日曆，隔一段時間再 `list_calendars` 一次：iCloud 曾把剛刪的日曆以新的 id 帶回來
（2026-11-05，空的）。

## Release gate：event_ids 搭配 span this / future 的 dry run 與實際刪除（#452）

#452 讓 `delete_events_batch` 以 `event_ids` 搭配 span `this` / `future` 時，dry run 與實際呼叫走同一個
`BatchRowSequence`。單元測試只到 handler 與 `SeriesModel`；「場次自己的 id 以 span `future` 刪除後，系列從該時段起
被刪掉、較晚場次自己的 id 不再解析得到」原本只在依日期範圍時於 iCloud 量過（2026-10-20）；依 `event_ids` 在 2026-11-09 用 repo 內 build 的 binary 量過（見本節末），用出版的 binary 重跑還沒做。這是 stateless 的，**出 #452 的
那個版本打 tag 之前**，用剛 build 的 binary 的 `--cli`（見上表），只在名稱含 `#452` 的拋棄式日曆上，每個形狀用新的系列：

1. 一次性事件 A：`event_ids: [A, A]`、span `this`，dry run 第二列 `error` 是 `Event not found: an earlier row of this call
   deleted it` → 實際呼叫 `succeeded: 1`、`failed: 1`，`failures` 的那一列同一句；
2. 每週 5 場的系列，單獨改第 2 場與第 4 場的標題 → `list_events` 取兩者自己的 id（`/RID=`）→ `event_ids: [第 2 場, 第 4 場]`、
   span `future`：dry run 第一列有 `also_deletes_later_occurrences: true` 與 `undo_note`、第二列 `covered_by_earlier_row: true`
   （帶日期，因為先查詢）、頂層 `covered_by_earlier_rows: 1`、沒有 `already_removed` → 實際呼叫 `succeeded: 1`、`failed: 0`、`already_removed: 1`、
   `following_occurrences_deleted` 只列第 2 場、有 `undo_note` → `list_events` 只剩第 1 場；
3. 同樣的系列，順序反過來（`[第 4 場, 第 2 場]`）：兩列都刪除，兩邊都沒有 `already_removed`，只剩第 1 場；
4. 同樣的系列，span `this`、`[第 2 場, 第 4 場]`：兩列都刪除、沒有標記，剩 3 場。
5. 同樣的系列（新建），`[第 2 場, 第 2 場的 id 把 /RID= 後的數字加一週的秒數再加 1]`、span `future`：第二個 id 從來不存在，
   dry run 第二列是 `error`、沒有 `already_removed` → 實際呼叫 `succeeded: 1`、`failed: 1`、沒有 `already_removed`。
   若實際呼叫把它算進 `already_removed`，就是呼叫前的查詢讓不存在的 `/RID=` 解析成別的東西，要回報。
6. 從第一個場次切（新建系列，單獨改第 1 場與第 3 場的標題）：(a) `[第 1 場, 第 3 場]`、span `future`：dry run 第二列
   `covered_by_earlier_row: true` → 實際呼叫 `succeeded: 1`、`already_removed: 1`，`list_events` 一場都不剩；
   (b) 再新建同樣的系列，`[第 1 場, 第 3 場的 id 把 /RID= 後的數字加 1]`、span `future`：記下 dry run 第二列與實際呼叫
   `failures` 的 `error` 原文，兩邊都要失敗、都沒有 `already_removed`。第 5 步只在系列還留著時試不存在的 id；這一步在系列
   整個被刪掉之後試，若不存在的 `/RID=` 在其中一種狀態下解析成系列本身，兩邊的原文會不同（例如 `For recurring events,
   occurrence_date is required` 對 `Event not found`），要回報。
7. **沒有量過**：場次被移離原本的時段，使顯示的開始時間與時段的先後不同（例如把第 4 場移到第 2 場的前一天，再
   `[第 2 場, 第 4 場]`、span `future`；或把負責刪除的第 2 場移到第 4 場顯示的開始時間之後）。
   dry run 的 `covered_by_earlier_row` 與實際呼叫的 `already_removed` 是否仍對得上，`SeriesModel` 沒有建模；有空時量一次，
   記下兩邊的列，對不上就回報。

若第 2 步的實際呼叫回 `failed: 1`、`Event not found`（不是 `already_removed`），就是 `/RID=` 的時段比對在該來源不成立，
要回報到 #452。2026-11-09 已在 iCloud 用 repo 內 build 的 binary（Developer ID 簽章、`--cli`）做過第 1–4 步；verify r1 修正後（先查詢再算 `already_removed`、`undo_note`）重做第 1–5 步，五步都如上；verify r2 修正後（`covered_by_earlier_row`）重做第 2、5、6 步，都如上；第 5 步與第 6(b) 步兩邊的原文都是 dry run `Event not found: <id>`、實際呼叫 `Event not found`（結果見 #452 的 Verify-fix）；出版前用出版的 binary 再做一次。結果記在 #452。結束後刪掉拋棄式日曆，隔一段時間再 `list_calendars` 一次。

## Release gate：行事曆操作與單純 copy_event 的 undo 紀錄（#273）

#273 的紀錄點（`createCalendar`、`updateCalendar`、`deleteCalendar`、`copyEvent`）只有原始碼 pin，undo 的拒絕與丟棄只在
未授權的 store 上用 handler 測試跑過。undo 是 stateful，`--cli` 走不到（見上表）。**出 #273 的那個版本打 tag 之前**，在重啟後的
session MCP 上（行為探測確認是新 binary 之後），只用名稱含 `#273` 的拋棄式日曆：

1. 在拋棄式日曆建一個一次性事件（對照的舊紀錄）→ `create_calendar` 建第二個拋棄式日曆 → `update_calendar` 改它的名稱 →
   `delete_calendar` 刪掉它 → `undo_history` 最上面三筆由上而下是 `Deleted calendar`、`Updated calendar`（舊名稱）、
   `Created calendar`，都帶 `(undo not available)`。
2. `undo` 三次：每次都拒絕、訊息不含日曆名稱、說下一次 undo 會復原更早的那筆，什麼都沒寫；第三次之後 `undo_history` 最上面是
   第 1 步的事件。第四次 `undo` 才刪掉那個事件。
3. 對同名再 `create_calendar` 一次（回傳既有日曆）：`undo_history` 沒有多一筆。
4. 單純 `copy_event` 把一個一次性事件複製到另一個拋棄式日曆 → `undo` 刪掉複本，原事件還在；再複製一次，在 Calendar.app 改複本
   的標題 → `undo` 以 `title` 拒絕、紀錄保留、`discard_id` 可移除。

結果記在 #273。結束後刪掉拋棄式日曆，用 `list_calendars` 確認。

## Release gate：batch undo 的部分還原（#287）

#287 的 `restore_available` 只有純函式（`UndoBatchPartialRestore`）、handler 與原始碼 pin 的測試；undo 是 stateful，`--cli`
走不到（見上表）。**出 #287 的那個版本打 tag 之前**，在重啟後的 session MCP 上做，只用名稱含 `#287` 的拋棄式日曆與清單。

**行為探測（什麼都不寫）**：session MCP 的 `undo` 帶 `restore_available: true` 與 `discard_id: "00000000-0000-0000-0000-000000000000"`。
新 binary 回 `restore_available cannot be combined with discard_id`；舊 binary 在 dispatch 就以不認得的參數拒絕（#448）。兩者都不碰
undo history。

**日曆與清單的建立、刪除，以及建事件與提醒事項，一律用 `--cli`**（各自獨立的 process，與 #369 第 10 步同理）：`create_calendar`
與 `delete_calendar` 會記一筆 `.calendarOperation`，它的 undo 被拒絕並丟棄，若在 session 上做，第一次 `undo` 會碰到它而不是批次。
session MCP 上只做批次刪除（一律帶 `dry_run: false`）、`undo`、`redo`、`undo_history`、`list_calendars`。每一步開始前先看
`undo_history`，最上面要是那一步的批次紀錄。

**跨 process 刪除的確認**：每次依賴「`--cli` 刪掉的日曆或清單」的 `undo` 之前，先在 session 上跑 `list_calendars`，確認 session
也看不到它。session 若仍看得到，記下來並停在這裡：這表示跨 process 的刪除沒有傳到長駐 process 的 store，本身就是一個發現，要回報。

1. `--cli`：建拋棄式日曆 A、B，各建兩個一次性事件 → session：`delete_events_batch` 用 `event_ids` 刪掉這四個（`dry_run: false`）→
   `--cli`：刪掉日曆 B → session：`list_calendars` 確認看不到 B → session：`undo`（不帶參數）：整批拒絕（`2 of its 4 deleted items cannot be restored`），訊息有 `restore_available set to true`，
   `undo_history` 最上面仍是 `Batch (4 operations)`；
2. session：`undo` 帶 `restore_available: true`：`success: true`、`partial: true`、`kept: 2`，訊息開頭是 `Undone batch (2 operations).`，
   接著 `2 items of this batch were not restored, ... 2 events in a calendar that is not available: ...`，不寫行事曆名稱；`--cli`：
   `list_events` 限定日曆 A，兩個事件回來；`undo_history` 最上面是 `Batch (2 operations)`、id 與第 1 步相同，`redo_available` 是 1；
3. session：`redo`：`success: false`，指向重做刪除的工具，什麼都沒寫；`undo_history` 最上面仍是第 2 步的紀錄；
4. session：`undo` 帶 `discard_id` 為該 id：只丟掉那 2 筆，`description` 是 `Batch (2 operations)`；
5. 提醒事項：`--cli` 建拋棄式清單 C、D，各建兩個提醒事項 → session：`delete_reminders_batch` 刪掉這四個 → `--cli`：刪掉清單 D →
   session：`list_calendars` 確認看不到 D → session：`undo` 帶 `restore_available: true`：`kept: 2`，訊息是 `2 reminders in a list that is not available: ...`，C 的兩筆回來
   （`cleanup_completed_reminders` 記的是同一種紀錄）；
6. 同第 5 步，但 `--cli` 在 `undo` 之前先建一個與 D 同名的新清單：仍是 `kept: 2`（同名的清單不算，#242）；
7. **需要使用者在場（切換真實帳號）**：只在有 Google 或 Exchange 等非 iCloud 帳號時做，否則記成無法執行。使用者在該帳號裡手動建
   拋棄式日曆 G（`create_calendar` 只能建在預設來源），`--cli` 建拋棄式日曆 H，並用 `list_calendars` 確認 H 的來源是 iCloud（不是的話，
   由使用者在 iCloud 建 H）→ `--cli` 在 G 與 H 各建兩個事件 → session：`delete_events_batch` 刪掉這四個（`dry_run: false`）→ 使用者在
   該帳號的網頁版或另一台裝置確認 G 的兩個刪除已到伺服器 → 使用者在「系統設定 > 網際網路帳號」關掉該帳號的行事曆 → `--cli` 與
   session 的 `list_calendars` 都確認看不到 G → session：`undo` 帶 `restore_available: true`：`kept: 2`，H 的兩個回來 → 使用者把該帳號
   的行事曆打開 → `--cli` 與 session 的 `list_calendars` 都確認 G 回來且 id 與原本相同（不同就記下來回報，這一步到此為止）→ session：
   `undo`（不帶參數）：還原 G 的兩個事件，紀錄消失；
8. 全部擋住：`--cli` 建拋棄式日曆 E 與兩個事件 → session：`delete_events_batch` 刪掉它們（`dry_run: false`）→ `--cli`：刪掉 E →
   session：`list_calendars` 確認看不到 E → session：`undo` 帶 `restore_available: true`：仍是整批拒絕（`2 of its 2 deleted items
   cannot be restored`，結尾是 `restore_available was passed, but when the calendars and lists were read again for it, no item had its
   calendar or list in place`，不叫人帶 `restore_available`），紀錄整筆保留；之後用 `discard_id` 放棄它。

結果記在 #287。結束後用 `--cli` 刪掉拋棄式日曆與清單（G 由使用者刪），隔一段時間再用 `list_calendars` 確認兩次。

## Release gate：update-undo 的 keep_later_edits（#265）

#265 的合併只有純函式、記憶體內物件與原始碼結構測試（`UndoKeepLaterEditsTests`、`UndoKeepLaterEditsWiringTests`、
`UndoKeepLaterEditsHandlerTests`）；遮罩寫入在 EventKit 存檔後的實際結果沒有在裝置上看過，而 undo 有狀態，`--cli`
走不到。**出 #265 的那個版本打 tag 之前**，在重啟後的 session MCP 上（行為探測確認是新 binary 之後：被拒絕的
update-undo 訊息裡有 `The update changed:`），只用名稱含 `#265` 的拋棄式日曆與清單。「之後的編輯」一律用另一個
`--cli` process 做（它不進 session 的 undo stack，對 session 的紀錄來說就是別的 process），不用 AppleScript。
**每一步合併之後，都用 `--cli` 讀回「沒有還原的欄位」並確認跟合併前一樣**（PR #504 第 1 輪 M1：EventKit 存檔可能連帶改到
沒寫的欄位）：事件看 `start`/`end`、`location`、`structured_location`（含座標）、`alarms`、`availability`；提醒事項看
`due`、`start`、`alarms`、`reminder_recurrence_rules`、`is_completed`。

1. session：`create_event` 一次性事件（標題 A、地點 L0、`alarms_minutes_offsets: [15]`）→ session：`update_event` 改標題 B →
   `--cli`：`update_event` 把地點改成 L1 → session：`undo`：拒絕，訊息有 `The update changed: title. Changed after it:
   location.` 與 `keep_later_edits set to true`，紀錄還在 → session：`undo` 帶 `keep_later_edits: true`：回應寫還原了
   title、保留了 location → `--cli` 讀回：標題 A、地點 L1，起訖、鬧鐘 [15] 不變。
2. 重疊：同上，但 session 改 `start_time`/`end_time`，`--cli` 改 `timezone` → `undo` 帶 `keep_later_edits: true`：拒絕、
   什麼都沒寫、紀錄保留 → `discard_id` 移除。
3. 一次性提醒事項：session：`create_reminder`（標題 A、帶時間的 `due_date`、`alarms_minutes_offsets: [15]`）→ session：
   `update_reminder` 改標題 B → `--cli`：`update_reminder` 改 `priority` → session：`undo` 帶 `keep_later_edits: true` →
   `--cli` 讀回：標題 A、priority 是新值，到期、鬧鐘不變。
4. 重複提醒事項：session：`create_reminder`（每週、帶時間的到期與 [15]）→ session：`update_reminder` 改標題 → `--cli`：
   改 `notes` → session：`undo` 帶 `keep_later_edits: true` → 讀回：標題還原、notes 是新值，`reminder_recurrence_rules`、
   到期、鬧鐘不變。
5. 提醒事項的連動組：session：`update_reminder` 改 `due_date` → `--cli`：`update_reminder` 加 `recurrence` → session：
   `undo` 帶 `keep_later_edits: true`：拒絕、什麼都沒寫。
6. 完成狀態跟日期同組（M2）：重複提醒事項 → session：`update_reminder` 帶 `clear_recurrence: true` → `--cli`：
   `complete_reminder` → session：`undo` 帶 `keep_later_edits: true`：拒絕（completed 在這次修改改過的範圍內）、
   什麼都沒寫、提醒事項仍是已完成且沒有規則。
7. 全天與鬧鐘同組（PR #504 第 2 輪）：
   (a) 一次性事件（有時間、[15]）→ session：`update_event` 帶 `all_day: true` → `--cli` 改 `alarms_minutes_offsets` →
       session：`undo` 帶 `keep_later_edits: true`：拒絕（alarms 在這次修改改過的範圍內）、什麼都沒寫、紀錄保留；
   (b) 反方向：全天事件 → session：`update_event` 改成有時間（`all_day: false`、起訖）→ `--cli` 改 `alarms_minutes_offsets`
       → session：`undo` 帶 `keep_later_edits: true`：拒絕、什麼都沒寫、紀錄保留；
   (c) 一次性事件（有時間、[15]）→ session：`update_event` 帶 `all_day: true` → `--cli` 改標題 → session：`undo` 帶
       `keep_later_edits: true` → 讀回：回到有時間、起訖是原值、標題是新值，鬧鐘是 [15]（多出或少了鬧鐘就回報）。
8. 日曆與時間同組：拋棄式日曆 C、D → 在 C 建一次性事件 → session：`update_event` 帶 `calendar_name` D → `--cli`：
   把 availability 改成 free（另做一次改鬧鐘）→ session：`undo` 帶 `keep_later_edits: true`：拒絕、什麼都沒寫。
   第 2 輪 LOW 3：另一個一次性事件 → session 改標題 → `--cli` 用 `update_event` 帶 `calendar_name` D 搬走 → 刪掉 C
   → session：`undo` 帶 `keep_later_edits: true`：還原標題、事件留在 D（沒有因為 C 不在而拒絕），回應用的是現在的標題。
9. 座標（M3）：一次性事件，地點 "Room"、沒有座標 → session：`update_event` 帶 `structured_location`（同標題、加座標）
   → `--cli` 改標題 → session：`undo`：拒絕訊息寫 `The update changed: structured_location` → `undo` 帶
   `keep_later_edits: true` → 讀回：地點 "Room" 沒有座標、標題是新值。
10. 原本沒有地點（第 1 輪 LOW 4）：一次性事件、沒有地點 → session：`update_event` 帶 `structured_location` → `--cli` 改
    `notes` → session：`undo` 帶 `keep_later_edits: true` → 讀回：`location` 與 `structured_location` 都沒有、notes 是新值。
11. 不帶參數：第 1 步的形狀再做一次，`undo` 不帶 `keep_later_edits`：照舊拒絕、紀錄保留，`--cli` 讀回標題 B、地點 L1。
12. 第 1 步合併之後 `redo`：回 `Cannot redo the update`、訊息寫 `it stays as the undo left it`、什麼都沒寫。

結果記在 #265。結束後刪掉拋棄式日曆與清單，用 `list_calendars` 確認沒有名稱含 `#265` 的殘留。

## Release gate: the reminder write store (#459)

#459 commits existing reminder and list writes on a separate store. The commit itself, the failed-commit
case (1010) and the batch's store replacement were checked on 2026-11-09 in one process, through a lease
injected by a local probe. Undo and redo are stateful, and `--cli` cannot reach them (see the table above).
**Before tagging the release that ships #459**, run these on the session MCP after a restart, once a
behaviour probe has confirmed the new binary. Use only a disposable list whose name contains `#459`:

1. Run `create_reminder` and then `update_reminder` on the title and notes. A `list_reminders` read shows the new values. Then `undo`: the old values come back. Then `redo`: it is refused (`Cannot redo the update`, nothing written; redo does not apply updates again). Redo separately on a completion: `complete_reminder` on a one-off reminder, `undo` (it is open again), `redo` (it is completed again).
2. Run `complete_reminder` on a weekly reminder: it succeeds and rolls over (a refusal saying the reminder is no longer at the occurrence this server read means the occurrence check of PR #507 round 4 misfires on this source). Then `undo`: refused by the occurrence identity guard (`its identifier no longer resolves to the recorded occurrence`), the record is discarded, and `list_reminders` (`filter: all`) shows nothing changed by it: the next occurrence is still open and the completed one still completed.
3. Run `delete_reminders_batch` on three reminders, then `undo`: all three come back.
4. Run `update_calendar` to rename the list: the response's `calendar` is the new name (it is read off this server's list after `rollback()` and `refresh()`, which was measured for reminders only), and `list_calendars` shows the new name.
5. After each step, `undo_history` shows the expected top record, and no step answers with `writeStoreBusy`.
6. Dates through the copy (PR #507 round 2): on a reminder with a timed start and due in a zone other than the host's, `update_reminder` only the due (another time the same day), then only the title, then `undo` twice. After each step `list_reminders` shows the start, the due and their zone as the step leaves them (the start the call did not touch keeps its stored value; the zone survives).
7. A list deletion on the write store: create a second disposable `#459` list, `delete_calendar` it, and right after it `list_calendars` and a `create_reminder` naming that list: the list is not listed and the create answers that the list is not found.
8. The occurrence check of undo and redo (PR #507 round 5): `complete_reminder` on a one-off reminder, `undo`, `redo`: both succeed (the check passes on a one-off). Then on a weekly reminder whose completion the store does not roll over in place (on iCloud it does, and the identity guard refuses first, step 2): `complete_reminder`, `undo`: succeeds, and the reminder is open at the same occurrence. Then `update_reminder` on the title of a weekly reminder, `undo`: succeeds. A refusal that says the reminder "is no longer at the occurrence that was checked" in any of these means the check misfires on this source. The refusal itself needs another process to complete the reminder between the identity check and the write, and is covered by `ReminderHistoryOccurrenceTests` only.
9. `realign_to_due` against a due changed elsewhere (PR #507 round 6, a known limit, not a pass condition): a reminder with a timed due D1 and an absolute alarm at D1 → `--cli` `update_reminder` moves the due to D2 → right after, `update_reminder` with only `realign_to_due: true` on the session MCP → record `date_sync` and the start, due and alarm `list_reminders` reads back. Aligned to D2 is the expected case (the refresh before the call picked D2 up); aligned to D1 with `aligned: false` is the known limit, and is recorded on #459.

Steps 6 to 9 cover the copy order of round 1, the list removal, the history occurrence check of round 5 and the realign limit of round 6, which the device run of 2026-11-09 did not exercise. Record the results on #459. Delete the list afterwards and confirm with `list_calendars`.

## Release gate：刪除過場次的系列改時間（#503）

#503 的檢查（`DeletedOccurrenceCheck` 與 `deletedOccurrenceVerdict`）的純邏輯有單元測試，接線只有原始碼釘選；EventKit 的系列
物件、`occurrenceDate`、`/RID=` id 與列出範圍合在一起之後判定對不對、拒絕之後物件有沒有被動到，只能在裝置上看（PR #505
round 6 的 MEDIUM 1）。拒絕不寫入、也不進 undo，是 stateless 的，所以**出 #503 的那個版本打 tag 之前**，用剛 build 的
binary 的 `--cli`，只在名稱含 `#503` 的拋棄式日曆上做。每個系列都是每週 10:00、有 `end_date` 的 timed 系列，標題各不相同；
每次被拒絕之後，用另一次 `--cli` 的 `list_events`（只列這個拋棄式日曆）讀回整個系列，逐場比對 title、start、end、notes、
location、alarms，與拒絕前相同。每個系列的 `end_date` 至少放在最後一場之後一週：#509 的檢查排在 #503 之前，結束時刻貼近
最後一場時，往後移的時間會先被 #509 拒絕，回的是 #509 的文字，第 3 步預期成功的那一步也會被擋：

1. **第一場被刪**：`delete_event` span `this` 刪第一場 → 用系列 id、span `future`、`occurrence_date` 為第三場（第一個剩下的場次之後）、
   帶新的 `start_time` 與 `end_time` → 以 unknown 拒絕，訊息寫「its first slot cannot be shown (it is read through its first
   remaining occurrence, because its first occurrence was deleted)」，什麼都沒寫。改用 span `all` 時，#326 會在 #503 之前以
   「This series' first occurrence was deleted, so updating it from its first remaining occurrence would split it into a new
   series…」拒絕，這也算過（同樣什麼都沒寫）。
2. **第一場單獨移動、較後一場被刪**：`update_event` span `this` 把第一場從 10:00 移到 12:00 → 刪第三場 → 用系列 id、span `all`
   寫 `start_time` 12:00（與對應的 `end_time`）→ 拒絕（deleted 或 unknown 都算過），什麼都沒寫，第三場沒有回來。
3. **從最後一個刪除場次之後的場次起改時間**：刪第二場 → 用系列 id、span `future`、`occurrence_date` 為第四場、新的 time of day →
   成功；讀回時第二場仍不在，第四場起是新的時間，第一、三場不變。

任何一步拒絕後讀回的欄位有變、或第 3 步第二場回來，就是 bug，回報到 #503。結果記在 #503。結束後刪掉拋棄式日曆，隔一分鐘以上
`list_calendars` 兩次，名稱含 `#503` 的都是 0。

## Release gate: rule end shift (#509)

#509 的檢查（`RuleEndShift`）只有純函式與原始碼釘選的測試。PR #510 round 5 加的形狀沒有在裝置上量過：經系列 ID 改整個系列、
第一場單獨移動過時，store 是從第一場顯示的時間、還是從它原本的時段重新展開規則，不知道。檢查兩個都讀，不論哪一個都會拒絕，
所以這一步**不擋 tag**；量到的結果用來決定能不能把檢查收窄。拒絕不寫入、也不進 undo，是 stateless 的，用剛 build 的 binary 的
`--cli`（見上表；不用 AppleScript），只在名稱含 `#509` 的拋棄式日曆上做，每個系列用不同的標題：

1. 建從下週開始、每週 10:00、5 場的系列（還沒有場次發生，#451 才不會先拒絕），`recurrence.end_date` 設在最後一場當天 10:30 → `update_event` span `this`、`occurrence_date`
   為第一場，把第一場單獨移到 11:00（結束時間跟著移）；
2. 用系列 ID、span `all`、`start_time` 為第一天 10:40（`end_time` 對應）：要被拒絕（訊息含 `#509`），什麼都沒寫；用另一次
   `--cli` 的 `list_events`（只列這個拋棄式日曆）讀回 5 場，逐場比對 title、start、end 與拒絕前相同；
3. 會被放行的變形，用來記錄 store 從哪個開始時間展開：另建同樣的系列並同樣移動第一場，用系列 ID、span `all`、`start_time`
   10:40，同一次呼叫帶 `recurrence`（每週、`end_date` 為最後一場之後一週）。成功後讀回，記下每一場的開始時間與場數：
   第一場留在 11:00 還是變成 10:40、各場是不是都在 10:40、有沒有多出或少了一場。

第 2 步沒被拒絕、或拒絕後讀回的欄位有變，就是 bug，回報到 #509；第 3 步的結果記在 #509。結束後刪掉拋棄式日曆，隔一分鐘以上
`list_calendars` 兩次，名稱含 `#509` 的都是 0。

## Release gate：跨帳號整串搬移的 undo（#511）

#511 的檢查（`SeriesMoveUndo.deletedOccurrenceRefusal` 與 `seriesMoveBackRefusal`）只有純函式與原始碼釘選的測試。undo 是
stateful，`--cli` 走不到（見上表），而跨帳號的搬移需要第二個帳號，所以**有 Google 或 Exchange 帳號時**，在重啟後的 session MCP 上
（行為探測確認是新 binary 之後）做；沒有第二個帳號就記成無法執行，不擋 tag。使用者在該帳號手動建拋棄式日曆 G（`create_calendar`
只建在預設來源），`--cli` 建 iCloud 的拋棄式日曆 A，名稱都含 `#511`。系列的建立與刪場次都用 `--cli`，不進 session 的 undo stack：

1. `--cli` 在 A 建從下週開始、每週 5 場、有 `end_date` 的系列 → session：`move_events_batch` 用系列 ID、span `all` 搬到 G
   （沒有刪過的場次，#503 放行），記下回應裡的新 ID；
2. 另一次 `--cli` 的 `list_events`（只列 G）讀回搬過去的 5 場，依開始時間取第三場自己的 id（含 `/RID=`）→ `--cli` 的
   `delete_event` span `this` 用那個 id（或用系列 ID 加第三場的 `occurrence_date`）刪掉它 → 再一次 `--cli` 的 `list_events`
   確認第一場還在、第三場不見（4 場）。刪錯了就停下來，這一步不算數；
3. session：先 `list_events`（只列 G），確認 session 也看到 4 場；仍是 5 場就停下來回報（跨 process 的刪除沒傳到長駐 store，
   見 #287 的同一個檢查）→ session：`undo`：要以「Cannot undo the move of the recurring event '…': moving the whole series back
   to its original calendar in another account」拒絕（訊息含系列標題、`#503`、`check them afterwards` 與 `discard_id`），
   什麼都沒寫：另一次 `--cli` 的 `list_events` 讀回 G 有 4 場、A 沒有；`undo_history` 最上面仍是那筆搬移 → `undo` 帶它的
   `discard_id` 移除；
4. 經場次自己的 id 搬（#426）：同第 1 步，但先用 `--cli` 單獨改第二場的標題，再用它自己的 id（含 `/RID=`）帶 span `all` 搬整串，其餘同第 2、3 步，結果要相同
   （回應是那段拒絕，不是「the series could not be listed」）；
5. 對照組：同第 1 步但不刪場次 → session：`undo`：系列回到 A，5 場都在。跨帳號搬回本身沒有量過，記下讀回的場次數。

結果記在 #511。結束後刪掉拋棄式日曆（G 由使用者刪），隔一分鐘以上 `list_calendars` 兩次，名稱含 `#511` 的都是 0。

## Release gate：沒有結束時刻的每月系列改時區（#513）

#513 的拒絕（`RuleEndShift.refusal` 在沒有結束時刻時的月底檢查）只有純函式與原始碼釘選的測試，是從規則語意推得的：store 怎麼依新
時區重新展開每月規則沒有量過。拒絕不寫入、也不進 undo，是 stateless 的，所以**不擋 tag**：用剛 build 的 binary 的 `--cli`（見上表；
不用 AppleScript），只在名稱含 `#513` 的拋棄式日曆上做。系列要還沒開始（第一場在未來），#478 才不會先拒絕；用 `occurrence_count`
結束、開始日在 28 日以前的系列，#503 掃描涵蓋得到，回應的才是 #513 的拒絕而不是 #503 的（開始日在 29 到 31 日的 count 系列，#503 本來就拒絕；#506 之後，沒有結束、開始日在 28 日以前的系列改開始或時區，
#503 改成只檢查到兩年後，同帳號時 #513 是唯一的拒絕）：

1. 建每月、`occurrence_count: 6`、不帶 `days_of_month` 的系列，第一場 2026-12-01 05:00、`timezone` Asia/Tokyo（洛杉磯是 11-30）；
2. `update_event` 用系列 ID、span `all`，只帶 `timezone: "America/Los_Angeles"`：要被拒絕，訊息含 `#513`（不是 #503 的 not covered），
   什麼都沒寫；另一次 `--cli` 的 `list_events` 讀回 6 場的開始時間與時區，與拒絕前相同；
3. 對照（#503 與 #513 都放行的形狀）：另建第一場 2027-03-01 05:00 Asia/Tokyo、`occurrence_count: 6` 的同樣系列（洛杉磯是 2-28），
   同樣只改時區：要成功；讀回 6 場，記下每一場在洛杉磯的日子與場數（都在 28 日，還是之後回到月底或 1 日、有沒有少一場）。這一步量的
   是 store 怎麼展開，記在 #513，用來決定這項拒絕能不能收窄，以及 1 日到 28 日之間的換日要不要也擋。

結果記在 #513。結束後刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#513` 的都是 0。

## Release gate：開放式系列的兩年刪除檢查（#506）

#506 讓 #503 的檢查在列不完整個系列時（沒有結束日、結束在開始後約五年以上、次數推算不出結束），對同帳號、不改規則樣式也不改
`all_day` 的開始、結束或時區修改，只檢查到「現在加兩年」：
寫入碰到的場次中沒有單獨刪除的場次，而且列出範圍從這次寫入碰到的第一個場次起、沒有缺口地涵蓋到期限，就放行，回應帶
`deleted_occurrences_checked_until` 與 `deleted_occurrences_note`。判定（`DeletedOccurrenceHorizon`、`verdict` 的 `noneThrough`）
有純函式測試，接線只有原始碼釘選。拒絕不寫入、放行的 update 也不進 undo（循環事件的 update-undo 一律拒絕），是 stateless 的：
用剛 build 的 binary 的 `--cli`（見上表；不用 AppleScript、不用 session MCP），只在名稱含 `#506` 的拋棄式日曆上做，每個形狀用
新的系列與自己的標題，寫入前後都用另一次 `--cli` 的 `list_events`（只列這個拋棄式日曆）讀回。結束後刪掉拋棄式日曆，隔一分鐘以上
`list_calendars` 兩次，名稱含 `#506` 的都是 0。

下面有三次量測，用的 binary 不同。前兩次都在 PR #521 的兩輪 verify 修正**之前**：那些修正改了列出範圍的決定（先看原本的範圍
涵不涵蓋）、`all_day` 不帶期限、繞路的起點與拒絕原因的順序、拒絕訊息寫出的日期區間、展開上限的邊界。第三次在合併後的 `main`
（`b226968`）上，是出版的程式的依據；前兩次留作紀錄。

**2026-11-12 第一次**（iCloud，PR #521 在措辭修改與兩輪 verify 修正之前 build 的 binary，Developer ID 簽章）。都是 Asia/Taipei
每週 10:00、沒有結束日的系列，以 span `all` 改到 15:00：

1. 從 2026-11-16 起、沒有刪除：`updated`，期限內前後都是 104 場，`deleted_occurrences_checked_until` 是 2031-11-15。
2. 刪掉 2027-03-01（期限內）：拒絕（deleted 的文字、給 span `future` 的路），前後都是 103 場，什麼都沒寫。
3. 刪掉 2032-01-05（列出範圍之後）：`updated`，那一場以 15:00 回來（接受的風險）；另一個系列刪掉 2030-06-03（期限之後、
   列出範圍之內）：拒絕，什麼都沒寫。
4. 從 2021-11-01 起：`updated`，檢查到 2029-11-14（多列了現在前後的範圍）；從 2016-11-07 起：span `all` 以
   `horizonNotReached` 拒絕，從 2026-11-16 用 span `future`：`updated`，檢查到 2029-11-14。
5. 從 2018-11-12 起的每日系列：這次呼叫 6.16 s；本週開始的每日系列 2.16 s（日曆裡只有這個系列，#520）。#520 之後（2026-11-13，release build、
   Developer ID 簽章，各三次的中位數，每個數字是一次 `--cli` 整個 process 的時間；日曆建在預設來源，沒有讀回來源，推定是 iCloud）：同樣的兩個呼叫 0.32 s 與 0.21 s，當天的 `main` 是 5.81 s 與 2.07 s；除了跟著呼叫時鐘走的 `deleted_occurrences_checked_until`，回應與讀回相同。#527 之後，#503 的 baseline 與刪除檢查列同一段日期時共用一次列出；這次呼叫裡其他的列出照舊，其中好幾個會在自己的檢查執行時再列一次同一段日期。#533 之後，#509 的規則結束檢查需要系列第一個時段時先列出，之後 baseline 或 verdict 讀同一段日期時沿用那一次列出。
   #527 是另一次量測（2026-11-13，iCloud，來源從拋棄式日曆讀回；另一批拋棄式日曆、當天另一個時間；release build、Developer ID 簽章，兩輪各三次、`main` 與新 binary 交錯，
   寫的是兩輪各自的中位數）。兩次量測都沒有記錄機器負載，所以下面的數字只能彼此比較，不能和上一句 #520 的 0.32 s、0.21 s 比（這裡的「修改前」就是 #520 之後的 `main`）。本週開始的系列
   單獨一個日曆時 0.35、0.37 s 變成 0.27、0.25 s，同一個日曆另有六個每日系列時 0.88、1.03 s 變成 0.50、0.57 s；2018 年開始的系列，兩者列的日期不同，仍各列一次，
   修改前 0.43、0.51 s、修改後 0.43、0.49 s，另有六個系列時修改前 1.12、1.22 s、修改後 1.11、1.15 s。24 對呼叫的回應除了 id 與跟著呼叫時鐘走的日期之外相同，八個時段的讀回相同。

**2026-11-12 第二次**（PR #521 的 `321e0a8` build，措辭修改之後、兩輪 verify 修正之前；Developer ID 簽章，`--cli`，拋棄式日曆
`#506 gate`）。
每一步都另建一個同形狀、在期限內單獨刪掉一場的系列，同樣的呼叫都以 #503 的 deleted 文字拒絕、讀回不變：

1. **只改 `end_time`**：從 2026-11-16 起每週 10:00–11:00 → 系列 id、span `all`、只帶 `end_time` 11:30：`updated`，到下兩年都是
   104 場、每場 10:00–11:30，`deleted_occurrences_checked_until` 2031-11-15。對照（刪 2027-02-15）：拒絕，103 場不變。
2. **還沒開始的系列改時區**：從 2026-12-07 起每週 10:00 Asia/Taipei → 系列 id、span `all`、只帶 `timezone: "America/New_York"`：
   `updated`，101 場、`item_timezone` 都是 America/New_York，檢查到 2031-12-06。store 保留第一場的瞬間、規則改在紐約的牆上時間
   展開：每場都是紐約 21:00（前一天），所以紐約進入夏令時間（2027-03-14）之後，臺北時間從 10:00 變成 09:00。這是時區修改本來的
   語意，不是這次的改動。對照（刪 2027-03-01）：拒絕，100 場不變。
3. **經場次自己的 id（#416/#428）**：從 2026-11-16 起每週 10:00 → `--cli` 的 span `this` 只改第一場的標題 → 系列 id、span `all`、
   `start_time` 2026-11-16 15:00（`end_time` 16:00）：`updated`，回應有 `occurrence_id`（第一場的 `/RID=`）與
   `deleted_occurrences_checked_until` 2031-11-15；104 場都在 15:00–16:00，第一場保留改過的標題。對照（刪 2027-02-15）：拒絕，
   訊息是經系列 id 那一種（span `this` 帶 `occurrence_date`、從某天起沒有量過的路），103 場不變。
6. **舊系列從較後的場次起**：從 2016-11-07 起每週 10:00 → 系列 id、span `all`、第一天 15:00：以 `horizonNotReached` 拒絕
   （當時的措辭：「the check cannot list the series whole, and the listing does not reach two years from now without a gap…」），
   讀回不變 → 同一個系列 span `future`、`occurrence_date` 2026-11-16、15:00：`updated`（新的系列 id、`id_changed: true`），
   檢查到 2029-11-14；2026-11-09 之前留在 10:00。對照（刪 2027-02-15，span `future`）：拒絕，105 場不變。

量完之後刪掉拋棄式日曆，`list_calendars` 在 09:49:55 與 09:51:03（+08:00）各查一次，名稱含 `#506` 的都是 0。

**2026-11-12 第三次，在合併後的 `main`（`b226968`）上**（Developer ID 簽章，`--cli`，一個名稱含 `#506` 的拋棄式日曆；結果全文在
#506 的留言 6830081462）。這一次沒有記錄拋棄式日曆在哪個來源：`create_calendar` 建在預設來源，推測是 iCloud，沒有讀回
確認。上面第二次的第 1、2、3、6 步照樣重做。放行的場數與檢查日期和第二次相同；每一步的對照系列（期限內刪掉一場）同樣被拒絕、
讀回不變，但**對照組的拒絕文字這次沒有記錄**（依程式，第 1、2、6 步的對照組文字現在會寫出可起算的區間，和第二次不同；第 3 步的
對照組經系列 id 走第一場自己的 id（#428），文字與第二次相同）。讀回的範圍是 2026-11-01 起到 2028-11-06（查詢到 2028-11-13），不是到
`deleted_occurrences_checked_until`，也不含更早的場次；放行的步驟比對的是場數，欄位只印了頭尾幾場（第 2 步的時區另外對全部讀回的場次取了集合）：

1. **只改 `end_time`**：`updated`，讀回 104 場（首末兩場是 10:00–11:30），檢查到 2031-11-15。
2. **還沒開始的系列改時區**：`updated`，讀回 101 場都是 America/New_York，檢查到 2031-12-06。這次只比對了前 3 場的臺北時間
   （都在紐約進入夏令時間之前），第二次記的 10:00 變 09:00 沒有重看。
3. **經場次自己的 id（#428）**：`updated`，回應有 `occurrence_id` 與 `deleted_occurrences_checked_until`；讀回 104 場（首兩場與末場在 15:00），
   第一場保留改過的標題。
6. **2016 年開始的系列**：span `all` 被拒絕、2026-11-01 之後的讀回不變（更早的場次沒有讀回；拒絕文字沒有記錄；依程式是 `horizonNotReached`，下面 A 的第二項記到了
   同一種文字）；從 2026-11-16 用 span `future`：`updated`，檢查到 2029-11-14。

兩個修正之後才有的形狀：

- **A. 舊系列、早年有刪除**：從 2016-11-07 起每週 10:00、沒有結束日，`--cli` span `this` 刪掉 2019-03-04 →
  - span `all` 改開始時間：拒絕、什麼都沒寫。訊息寫出可以起算的區間：`start from the occurrence on 2022-11-14T10:00:00+08:00, or a
    later one before 2029-11-14T15:52:28+08:00, that is not edited on its own`（後一個時間是列出範圍的結尾，跟著呼叫的時刻走）。
  - span `future` 從 2019-03-11（刪除之後的下一場）：以 `horizonNotReached` 拒絕、什麼都沒寫。
  - span `future` 從訊息寫的 2022-11-14：`updated`，檢查到 2029-11-14；2022-11-14 起在 15:00，之前留在 10:00，2019-03-04 仍然不在。
- **B. `all_day: true`、span `all`、沒有結束日的 timed 系列**（原本的第 4 步）：
  - 經系列 id、沒有單獨改過的場次：#442 拒絕，什麼都沒寫。
  - `--cli` span `this` 只改第一場的標題之後，經第一場自己的 id：#503 以 not covered 拒絕，什麼都沒寫。
  - 同一個形狀經系列 id（#428 的路）：同樣以 not covered 拒絕，什麼都沒寫。

量完之後刪掉拋棄式日曆。名稱含 `#506` 的日曆在 15:52:41（實作者）與 2026-11-13 的 00:47:37、00:48:52（+08:00，協調者用同一個
binary，事件日曆與提醒事項清單都數）都是 0。

**在 `b226968` 上沒量過的**（這份清單不保證完整；都不擋 tag）：

- 第 5 步（次數推算不出結束、或結束日在列出範圍之後），做法在下面。依程式判斷，它與已量的形狀走同一份列出範圍、同一個
  `verdict`，放行後寫的是同一段 `datePlan.datesToWrite`；#506 只改了判定、沒動寫入。
- 第一次量過、兩輪修正之後沒有重量的形狀：列出範圍之後的刪除（接受的風險）、期限之後但在列出範圍內的刪除、2021 年開始的系列
  （會多列現在前後的範圍）、每日系列的耗時。
- 修正帶來、只有純函式測試的行為：刪除之後沒有場次、或之後的場次都單獨改過時回 `nothingAfter`；有刪除、但之後沒有任何場次列得到
  期限時的路線文字；規則剛好展開 20,000 場的邊界；原本就列得完的系列不多列現在前後的範圍。
- iCloud 以外的來源。

**做法**（第 4 步已在 `b226968` 上量過，就是上面的 B；第 5 步沒量過）。每一形狀都另建一個在期限內刪掉一場的系列，同樣的呼叫要拒絕、
讀回不變；放行的預期是 `updated`、讀回範圍內的場數不變、回應有那兩個欄位。結果不同就記在 #506：

4. **`all_day: true`**（PR #521 verify r1 起，`all_day` 一律不帶期限）：從下週起每週 10:00、沒有結束日 →
   (a) 沒有單獨改過的場次，系列 id、span `all`、`all_day: true`：#442 在 #503 之前拒絕（列不完整個系列時，`refusesAllDayChange`
   的 `hasEditedOccurrence` 讀 `editedOccurrenceUnknown`）；(b) `--cli` 的 span `this` 只改第一場的標題，再用系列 id（或第一場自己的
   id）、span `all`、`all_day: true`：這條路 #442 不適用（#428 (h) 量過它放行開放式系列），#503 因為沒有期限而以 not covered 拒絕
   （`horizonFrom` 在 `all_day` 改變時是 nil，`DeletedOccurrenceHorizonWiringTests` 釘住）。兩種都回拒絕、什麼都沒寫；不需要另建刪除的
   對照組。若 (b) 放行，就是 `all_day` 拿到了期限，要回報。
5. **次數推算不出結束、或結束日在列出範圍之後**：(a) 每月、`days_of_month: [5, 20]`、`occurrence_count: 150`，第一場 2026-12-05；
   (b) 每週一三、`occurrence_count: 600`，第一場 2026-12-07（週一）；(c) 每週、`end_date` 在七年後、而且在某一場之後至少一週，
   第一場 2026-12-07。都是 10:00，改成第一天 09:00（往前移，#509 才不會先回它的文字）。第一場要落在規則的日子上，否則檢查以
   規則無法展開拒絕，這一步就不算數。5 的次數計算是 #503 已量過的 `expectedSlots` 在列得完的次數系列上用的同一段。

## Release gate：循環事件整串修改的 undo（#263）

> **#527**：這條 undo 的紀錄判定、復原前的比對與復原後的讀回（`SeriesUpdateUndo.occurrencesFollowOrKeep`、`sameSlots`、`diff`）
> 改成不逐一掃描時段。這項改動沒有裝置上的證據（undo 有狀態，`--cli` 走不到），只有與前一版程式逐一比對的測試；本節的步驟就是它的裝置檢查，
> 出含 #527 的版本之前要做，結果也記在 #527。

#263 讓 iCloud 上 span `all` 的 `update_event`（經系列自己的 id、只寫 title、notes、location，系列有結束、整串在
列出的四年之內）的 undo 能還原：復原前比對系列的 id、規則、帳號、欄位（#236）與單獨修改或刪除過的場次，全部和修改
之後一樣才寫，寫完讀回。比對與讀回只有純函式、原始碼結構與 handler 測試；EventKit 上的寫入與讀回沒有自動測試，undo
是 stateful，`--cli` 走不到（見上表）。**出 #263 的那個版本打 tag 之前**，在重啟後的 session MCP 上（行為探測確認是
新 binary 之後），只用名稱含 `#263` 的拋棄式 iCloud 日曆。系列的建立、場次的單獨修改與刪除都用 `--cli`（各自獨立的
process，不進 session 的 undo stack）；session 上只做 `update_event`、`undo`、`redo`、`undo_history`、`list_calendars`、`list_events`（第 8 步 H2 與第 8b 步）。
**開始之前**用 `list_calendars` 確認每個拋棄式日曆的 source 是 iCloud（`create_calendar` 只建在預設來源，#437）；不是的話停下來，
記成測試環境的問題（拋棄式日曆不在 iCloud），不是 iCloud 判定失敗。
除了第 8c 步，每個系列每週 10:00–11:00、6 次，**第一場在未來**（反向寫入只在還沒開始的系列量過，也避開 #451），帶 `end_date`，
放在**最後一場（第 6 場）之後、第 7 場會開始的 10:00 之前**，例如第 7 場那天的 09:00（end_date 含當天以內的場次；#509 會先拒絕
往後移的時間，這樣第 9 步往後移一小時也不會越過結束點而留下 marker；不設結束的系列一定拿到 marker），標題各不相同；各步寫的場次數
都是相對第一次 `list_events` 讀到的場次數；
每次 undo 之後用另一次 `--cli` 的 `list_events`（只列這個拋棄式日曆）讀回，逐場比對 title、start、end、notes、location：

0. **行為探測**（舊 binary 也會列 `(undo not available)`，分不出來）：先做第 9 步的第一個形狀（span `all` 改 `start_time`）→
   `undo` 的拒絕訊息要含 `Undo restores a whole-series update only when it passed only event_id, span and title, notes or location`
   與 `this one is not that shape`。舊 binary 的訊息是 `Undo does not restore updates that touched a recurring event`：停下來，測試
   表面不是新版。
1. **iCloud 判定**：`--cli` 建系列 A，notes 為 `A notes`、location 為 `Room A`（沒有座標）（第 2 場刪掉、第 4 場改標題，都用 `--cli` span `this`）→ session：
   `update_event` 系列 id、span `all`，改 `title`、`notes`、`location` → `undo_history` 最上面要是
   `Updated recurring event: … (whole series; undo restores its title, notes and location)`。出現 `(undo not available)`
   （第 0 步已確認是新 binary）就是 iCloud 判定（CalDAV、帳號標題 `iCloud`）在這台機器上不成立，或擷取沒有涵蓋整串，或第 4 場
不是「保留自己的標題」的形狀（`occurrencesFollowOrKeep`）：停下來回報到 #263，後面各步不算數。
2. **還原**：接著 `undo`：回 `Undone: restored the title, notes and location of the whole recurring event …`；讀回與修改前
   逐欄相同：第 2 場仍不在，第 4 場保留自己的標題、notes 與 location 回到修改前的值（2026-11-09 的 inverse 寫入就是這樣）。
   若回的是 `reading the series back did not show it as it was before the update`，記下列出的差異：可能是同一個 process 內
   剛寫入的讀回讀到舊的（本節的已知風險），用 `--cli` 讀回確認實際狀態再回報。接著 `redo`：回 `Cannot redo the update`、
   什麼都沒寫。
3. **之後單獨修改過一個場次**：新建系列 B → session：span `all` 改 `title` → `--cli`：`update_event` span `this` 改第 3 場的
   `notes` → session：`undo`：以 `occurrences of the series were changed on their own after the update (1 edited on its own)`
   拒絕，什麼都沒寫（讀回：標題仍是新的、第 3 場的 notes 是 `--cli` 寫的），`undo_history` 最上面仍是那一筆，訊息最後一句是
   `To go on, ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id.`
   → `undo` 帶該筆的 `discard_id` 移除。
4. **之後單獨刪掉一個場次**：新建系列 C → session：span `all` 改 `notes` → `--cli`：`delete_event` span `this` 刪第 5 場 →
   session：`undo`：以 `(1 deleted on its own)` 拒絕，什麼都沒寫，讀回 5 場、notes 是新的 → `discard_id` 移除。
5. **之後系列欄位被改**：新建系列 D → session：span `all` 改 `title` → `--cli`：span `all` 改 `location` → session：`undo`：
   以 #236 的 `was changed after this operation` 拒絕（列出 `location`），紀錄保留 → `discard_id` 移除。
6. **等過同步再復原**：新建系列 F（第 3 場用 `--cli` 改標題）→ session：span `all` 改 `location` → 等至少 60 秒、什麼都
   不改 → `undo` 要成功，讀回如第 2 步。以 #236 的欄位或 `changed on their own` 拒絕，就是同步後系列或場次的欄位自己變了：
   記下訊息列出的內容回報到 #263（#236 第 5 步、#466 第 2 步就是為這個存在）。
7. **寫回空值**：新建一個沒有 notes 也沒有 location 的系列 G（`--cli` 建立時不帶這兩個欄位） → session：span `all` 寫 `notes` 與 `location` → `undo` 要成功，
   讀回每一場的 notes 與 location 都是空的（反向寫入量過的是有值的欄位，清空沒有量過）。
8. **單獨修改過的場次本來就有要寫的值（marker）**：新建系列 H，用 `--cli` 把第 3 場的 `location` 單獨改成 `Room B` → session：
   span `all` 把 `location` 改成 `Room B` → `undo_history` 是 `(undo not available)`：那個場次自己的值和寫入的值相同，之後分不出
   來，反向寫入可能蓋掉它（`occurrencesFollowOrKeep`）。**變形（之前讀過的快取，量測）**：新建系列 H2 → session 先 `list_events`
   這個日曆（讓長駐 store 讀過它）→ `--cli` 把第 3 場的 `location` 單獨改成 `Room B` → session：span `all` 把 `location` 改成
   `Room B` → 預期 `(undo not available)`。修改前那次列出之前只是**要求** refresh（`refreshSourcesIfNecessary` 在背景執行），
   不保證列出是最新的；拿到可還原的紀錄，就記在 #263，當成列出讀到舊值的發現，不是 refresh 通過或失敗的判定。
   **量測（不算通過條件）**：新建系列 H3，notes 為 `Default`，用 `--cli` 把第 3 場的 notes 單獨改成 `Private` → session：span `all`
   把 notes 改成 `New` → 記下 `undo_history` 是可還原還是 `(undo not available)`，以及 `--cli` 讀回第 3 場的 notes：仍是 `Private`
   就是「保留」，可以 undo（undo 後第 3 場仍是 `Private`）；變成 `New` 就是被蓋掉，必須是 marker。結果記在 #263。
8b. **復原那一側的快取**：新建系列 I → session：span `all` 改 `notes`（要拿到可還原的紀錄）→ session：`list_events` 這個日曆
   （讓 session 讀一次，清掉修改留下的 refresh 旗標）→ `--cli`：單獨改第 3 場的 notes（另做一次：單獨刪第 3 場）→ session：`undo`：
   預期以 `changed on their own` 拒絕、什麼都沒寫、紀錄保留 → `discard_id` 移除。**若 undo 寫入了**（回 `Undone` 或 `reading the series
   back did not show it`），記在 #263，這次 release 擋下，不打 tag。
8c. **已經開始的系列**（本節唯一第一場在過去的系列）：用 `--cli` 建第一場在兩週前、每週 6 次、`end_date` 在最後一場之後一週的系列 J
   （開始與結束都在列出的日期內），用 `--cli` 單獨改一個未來場次的標題、刪掉另一個未來場次 → session：span `all` 改 `notes` →
   `undo_history` 要是可還原的紀錄 → `undo`：成功，讀回已發生與未發生的場次的 notes 都回到修改前，刪掉的場次仍不在，改過標題的場次
   保留自己的標題。反向寫入只在還沒開始的系列量過，這一步是已開始系列唯一的檢查；讀回不符就記在 #263。
8d. **第一場單獨移動過（marker）**：新建系列 K，用 `--cli` span `this` 把第一場往後移一小時 → session：span `all` 改 `title` →
   `undo_history` 是 `(undo not available)`。再做一次，第一場往後移一天（系列 K2）：同樣是 marker（`firstSlotRecordable`、
   `firstSlotIsPlain`）。拿到可還原的紀錄就記在 #263，這次 release 擋下。
8e. **清空欄位（量測，不算通過條件）**：新建系列 L，notes 為 `L notes`、location 為 `Room L` → session：span `all` 把 `notes` 與
   `location` 都改成 `""` → `undo_history` 記下是否可還原 → 可還原時 `undo`：記下是成功還原，還是被 #236 的 guard 以
   `was changed after this operation`（列出 `notes` 或 `structured_location`）拒絕；後者是已知限制（guard 精確比較 nil 與 ""），
   記在 #263。
9. **不還原的形狀（marker）**：新建系列 E → session：span `all` 改 `start_time` 一小時 → `undo_history` 是
   `(undo not available)`，`undo` 以 `it changed the whole series` 拒絕、紀錄被丟棄、系列不變。另建一個不設結束的系列，span
   `all` 改 `title`：同樣是 marker。
10. **非 iCloud 來源**（有 Google 或 Exchange 帳號時；沒有就記成無法執行）：在該來源手動建的拋棄式日曆建系列（同上，有結束），
   session：span `all` 改 `title` → `undo_history` 是 `(undo not available)`，`undo` 拒絕並丟棄，什麼都沒寫。

結果記在 #263。結束後刪掉拋棄式日曆（非 iCloud 來源的那個也要手動刪），隔一分鐘以上 `list_calendars` 兩次，名稱含 `#263`
的都是 0。

## Release gate：系列識別碼加日期指到被單獨修改過的場次（#532、#534、#535）

#532 讓 `update_event`、`delete_event`（span `this`／`future` 帶 `occurrence_date`）與 `move_events_batch`（span `this` 帶日期）
在查找落空時，改在那一天的事件裡找這個系列被單獨修改過、在那一天開始的場次，找到就拒絕並給出它的 id；#534 讓 `create_event`
的排除檢查把在排除日開始的這種場次算作仍然存在；#535 讓找不到的訊息印當地日期。PR #545 的縮小那一輪（idd-532-fix4）之後，
搜尋只看場次開始的那一天，不讀 `/RID=` 後面的數字、不列出系列：被移到別天的場次，用它被移走的那一天來指是指不到的，回應的是那一天開始的
東西（系列沒有場次在那一天開始時回找不到），與 `main` 相同（#574）。判定與訊息（`EditedOccurrenceAddress`）有純函式測試，呼叫點只有原始碼釘選：當天的列舉與 EventKit 讀到的 id
合起來對不對，只能在裝置上看。拒絕不寫入、也不進 undo，是 stateless 的，所以**出 #532 的那個版本打 tag 之前**，用剛 build
的 binary 的 `--cli`（見上表；不用 AppleScript），只在名稱含 `#532` 的拋棄式日曆上做。session MCP 只用在第 12 格：那一格量的
就是常駐 process，`--cli` 驗不了。每一格用新的系列（每週、有 `end_date`；下面紀錄的執行每個系列是 6 場，2026-12-07 到
2027-01-11 的週一，另有說明的除外）與自己的標題；每次被拒絕之後，用另一次 `--cli` 的 `list_events`（只列這個拋棄式日曆）讀回，
逐場比對 title、start、end 與拒絕前相同；**每個拒絕之後照訊息寫的再打一次，記下答案**（span `this`：要成功；span `future`：
逐欄記下是做了還是被 #416 拒絕，兩者都不算這次改動失敗，訊息承諾得比答案多才算）。任何一則拒絕訊息都不可以有原本的日期，
也不可以說場次「原本在那一天」：裡面的日期只有要求的那一天與場次的開始。

1. **U（update）**：`--cli` 單獨改第 3 場的標題 → 用系列 id 加第 3 場的日期：span `this` 改 `notes`、span `future` 改 `title`、
   span `future` 改 `start_time`：三個都被拒絕，訊息裡的 id 等於 `list_events` 顯示的那個，兩個 span `future` 的是 span
   `future` 的訊息（兩個方向、除了要求的那一天不寫日期、#550 那一句）。照訊息：把那個 id 當 `event_id`、不帶日期、span `this` 改 `notes`：
   成功。span `future` 經那個 id 改 `title`（預期接受）、改 `start_time`（預期被 #416 拒絕），再照訊息的另一條路（對該場次
   span `this`，以及系列 id 加下一個沒改過的場次的日期、span `future`、`start_time`）。對照：系列 id 加沒改過的場次的日期照舊成功。
2. **D（delete）**：同樣的系列，系列 id 加第 3 場的日期，span `this` 與 span `future`：都被拒絕，什麼都沒刪；span `future` 的
   訊息說從該場次原本的日期起刪、這個 server 讀不到那個日期，寫出兩個方向，除了要求的那一天不寫日期。新的系列上照 span `future` 的訊息，用那個
   id 帶 span `future` 刪除：第 3 場與之後的不見、前兩場還在。再做兩個新系列：第 3 場移到第 4 場之後、第 3 場移到第 2 場之前，
   各用它的 id 帶 span `future` 刪除，記下剩下哪些場次（這是 store 的行為，訊息的兩個方向要對得上：往後移的，要求那一天之前的
   場次也被刪；往前移的，兩天之間的場次留著）。
3. **M（move）**：系列 id 加第 3 場的日期、span `this` 搬到另一個拋棄式日曆：該列被拒絕，什麼都沒搬，同一次呼叫的另一列
   照常。照訊息：`event_ids` 放那個 id、`occurrence_dates` 放訊息寫的那一天（它開始的那一天，用場次自己的時區讀；與系列時區
   的那一天不同的形狀見第 11 格）：`split`。
4. **T（被移到別天的場次）**：第 3 場移到兩天後 → 系列 id 加它被移走的那一天：`update_event` 與 `delete_event` 回找不到
   （`(no occurrence on <那一天>)`），`move_events_batch` 的那一列回 `No occurrence of this event falls on occurrence_date.`，
   什麼都沒寫（與 `main` 相同；`list_events` 以它自己的 id 列出它）。加它現在開始的那一天：拒絕，給它的 id。照 move 的訊息
   （`occurrence_dates` 填現在開始的那一天）做一次並記下答案。
5. **X（排除日，#534）**：系列（不帶排除）建好後單獨改第 3 場的標題 → 同標題同開始、`excluded_occurrence_dates` 為第 3 場
   那一天的 `create_event`：回 #534 自己的衝突錯誤（`an occurrence of it that was edited on its own starts on <日期>`），不回
   `skipped`。對照：排除日是已刪掉的場次的日期：`skipped`；排除日是沒改過的場次的日期：原本的衝突錯誤（`still has an
   occurrence on`），文字不變。另兩格：把第 2 場移到排除日上（#534 的衝突錯誤，同一句）；把排除日原本的場次移到別天
   （`skipped`，已知限制）。`create_events_batch`：兩個項目，其中一個是上面
   會衝突的重試：該列失敗並帶衝突錯誤，另一列建立成功。
6. **R（依日期範圍刪除）**：`delete_events_batch` 依日期範圍涵蓋被改過的場次：照舊刪除（這條路沒改）。
7. **其他**：同一天有兩個在那一天開始的被改過的場次（一個原地修改、一個從別天移來）：兩個都列出；一個沒改過的場次加一個被移到
   同一天的場次：照舊解析到沒改過的那個；被刪掉的場次的日期：找不到，訊息是 `(no occurrence on <當地日期>)`（#535）；全天系列
   （再用 `TZ=America/Los_Angeles` 跑一次）；第一場被刪掉、之後的一場被改過的系列（那一場的 id 也是系列 id 加 `/RID=`，當天的
   列舉找得到它）；一個好幾年的每日系列上一次被拒絕的呼叫的耗時。
8. **F（沒有時區的系列，PR #545 verify r1）**：每週、晚上 20:00、`timezone` Asia/Taipei、有 `end_date`、還沒開始的系列 →
   `update_event` span `all` 帶 `clear_timezone: true`，讀回每一場的 `item_timezone` 都是空的 → 用系列 id 加某一場的日期、
   span `this` 把它移到兩天後 → 讀回它的 id（`/RID=` 後的數字是原本的牆上時間讀成 UTC 的秒數，#539；這一格不再依賴它，記下即可）。
   主機時區不是 UTC 時，用系列 id：
   - `update_event` span `this` 加原本那一天的隔天（系列在那天沒有場次）：找不到。修正之前的 build（`670a02b5`，2026-11-13
     量過）回的是拒絕，並給出別天那個場次的 id；
   - `update_event` span `this` 加原本那一天：找不到（被移走的場次，與有時區的系列相同）；
   - `update_event` span `this` 加它現在開始的那一天：拒絕，給它的 id，訊息裡沒有日期，只有要求的那一天；
   - 同一天的 `delete_event` span `future`：訊息說經那個 id 的刪除從那個場次原本的日期開始、在沒有時區的系列裡從那裡起刪掉什麼沒有量過、
     這個 server 讀不到那個日期，寫出兩個方向，並說 #549：這種系列裡，計時、本身沒有時區、`/RID=` 數字在這台 Mac 上讀成兩個不同瞬間的場次（數字給的牆上時間只出現一次、不被夏令時間切換跳過或重複，而且那時時差不是 0 時，就是如此），
     那個呼叫會被拒絕（沒有那些數字時不拒絕），只刪那一場用 `delete_event` 的 span `this`，整個系列或從某一場起的部分用行事曆 App；兩種讀法是同一個瞬間時（例如時差是 0、又不在夏令時間切換時）
     這個檢查不拒絕，結果沒有量過（#549 修正後的文字；修正前是「已知缺陷 #549」那一句）。
   - 照訊息做一次（另一個同樣的系列，場次移到下一場之後）：經它的 id 帶 span `future` 刪除。#549 修正之後：拒絕，什麼都沒刪（另一次
     `--cli` 的 `list_events` 只列這個日曆，場次數不變）。修正之前，`d4bdfebf` 與 `fc079df7` 的 build 上量到：原本日期之後的場次都刪了
     （它現在那一天之前的那一場也是），被移動的場次本身還在，回應是 `deleted`（#549）。照拒絕訊息走的那一步記在 #549 那一節。
   - 同一天的 `update_event` span `future` 改 `title`：拒絕，訊息有兩個方向與 #550 那一句；在有時區系列的訊息裡接在後面的那條路（`For the rest:`）
     這裡沒有，改成一段：計時、本身沒有時區、`/RID=` 數字在這台 Mac 上讀成兩個不同瞬間的場次（數字給的牆上時間只出現一次、不被夏令時間切換跳過或重複，而且那時時差不是 0 時，就是如此），那個呼叫會被拒絕（沒有那些數字時不拒絕），
     只改這一場用 `update_event` 的 span `this`（store 把那個場次回報為單獨修改過時，span `this` 拒絕重複規則或 `clear_recurrence`、改成全天（#564）、換成別的日曆的 `calendar_name`，各有自己的訊息；重複規則那一則與 `calendar_name` 那一則給的路在這種場次上都沒有量過，這段不重述），整個系列或從某一場起的部分用行事曆 App（#550 修正後）。照訊息做一次（場次移到下一場之後的那個形狀）：經它的 id 帶 span `future`
     改 `title`。#550 修正之後：拒絕，什麼都沒寫。修正之前，`d4bdfebf` 的 build 上量到（A2）：原本日期之後的場次都改了（它現在那一天之前
     的那一場也是），被移動的場次本身也改了；原本日期之前的兩場沒改。
9. **L（開始很久的系列，PR #545 verify r1）**：開始於六年多前、沒有結束的每週系列，把今年的一場移到兩天後 → 用系列 id 加
   它現在開始的那一天，`update_event` 與 `delete_event` 的 span `this`：都拒絕並給它的 id（當天的列舉與系列多久以前開始無關）。
   加它被移走的那一天：找不到（與第 4 格相同）。
10. **R3（被往後移的場次與 span `future`，PR #545 verify r1）**：第 3 場移到第 4 場之後 → 系列 id 加它現在開始的那一天、
    `update_event` span `future` 改 `title`：拒絕，訊息說經那個 id 的寫入從原本的日期開始、這個 server 讀不到那個日期，寫出兩個
    方向 → 照訊息用它的 id 帶 span `future` 改 `title`，記下哪些場次改了。再做往前移的形狀（第 3 場移到第 2 場之前），照樣做。
    另一個同形狀的系列：`delete_event` span `future`：拒絕 → 照訊息用它的 id 帶 span `future` 刪除，記下剩下哪些場次。
    結果要落在訊息的兩個方向裡：往後移的，要求那一天之前的場次也被寫到（刪掉）；往前移的，兩天之間的場次寫不到。
11. **Z（有自己時區的場次，PR #545 verify r1）**：系列在 Asia/Taipei、早上 08:00 → `update_event` span `this` 帶
    `timezone: "America/Los_Angeles"` 給第 3 場自己的時區（08:00 在臺北是洛杉磯的前一天）→ 讀回它的 `item_timezone` 與開始 →
    `move_events_batch` 用系列 id 加系列時區的那一天：該列被拒絕，訊息寫的是場次自己時區的那一天（前一天），並註明是場次
    自己時區的日期 → 照訊息寫的日期，`event_ids` 放那個 id 再搬一次：`split`；記下搬過去的事件是否保留自己的時區。
    修正之前的 build（`670a02b5`，2026-11-13 量過）的訊息寫系列時區的那一天，照著做回
    `No occurrence of this event falls on occurrence_date.`。
12. **常駐 process（session MCP；這一格沒有做過，出版前要做）**：`--cli` 的每次呼叫都是新的 store，看不出常駐 process 對另一個
    process 的修改讀到的是不是新的。在重啟後的 session MCP 上（行為探測確認是新 binary 之後）：session 先 `list_events` 讀過
    拋棄式日曆（讓常駐 store 讀過那個系列）→ 用 `--cli` 單獨改第 3 場的標題 → session：`update_event` 用系列 id 加第 3 場
    的日期、span `this`：要回帶那個 id 的拒絕，什麼都沒寫。回的是找不到、或照舊寫入，就記下來回報到 #532：常駐 store 沒有讀到
    另一個 process 的修改（#287、#511 的同一種檢查）。部分證據（不是 session MCP）：一個常駐 stdio process 先讀過日曆，另一個
    `--cli` process 改了場次，幾秒內在常駐 process 上用系列 id 加那一天打 `update_event`、`delete_event` 與 `move_events_batch`
    的一列，三個都回帶那個 id 的拒絕、什麼都沒寫。只做過這一種時序，每個 build 一次：`d4bdfebf`、`fc079df7`，以及縮小那一輪
    的 build（見下面的紀錄）。
13. **G（場次被修改之後才有時區的系列，PR #545 verify r2）**：沒有時區、晚上 20:00、每週、還沒開始的系列（第 8 格的做法），
    用 span `this` 原地改一場的標題、把另一場移到兩天後，讀回兩個 id（`/RID=` 是牆上時間讀成 UTC）→ 給系列一個時區。**這一步
    現在的 build 做不到**：`update_event` span `all` 帶 `timezone` 會被 #503 的檢查拒絕（#553），所以要用 #503 之前（commit
    `56d8d8c9` 之前）的簽章 repo build：2026-11-14 用的是一個 2026-11-06 的簽章 repo build，它的 commit 沒有記下來；重做時用
    `56d8d8c9` 之前任何一個 commit build 出來的簽章 binary，記下 commit。這種舊 build 沒有 #478／#479、#503、#509 的檢查，
    只能碰名稱含 `#532` 的拋棄式日曆。也可以由使用者在 Calendar.app 手動給時區（只在拋棄式日曆上；不可用 AppleScript 或
    osascript，那會跳出 Automation 授權）。讀回：`/RID=` 的數字要與給時區之前相同，並記下那幾天各有幾個事件（iCloud 上規則的
    場次會回來，被原地修改的那一天有兩個事件）。主機時區不是 UTC 時，用系列 id：
    - `update_event` span `this` 加原地修改那一場的隔天（那天沒有場次）：找不到。修正之前的 build（`d4bdfebf`）回的是拒絕，
      說那一天原本有場次、現在在前一天開始，並給出那個場次的 id；
    - 加被移動那一場的 `/RID=` 讀成時刻所在的那一天（那天沒有場次）：找不到（`d4bdfebf` 回的是點名那一場的拒絕）；
    - 加被移動那一場現在開始的那一天、span `this`：拒絕，給它的 id；
    - 同一天、`update_event` 與 `delete_event` 的 span `future`：拒絕，訊息除了要求的那一天不寫日期，寫出兩個方向與 #550 那一句（`d4bdfebf`
      印出差一天的原本日期；`fc079df7` 的 update 訊息說不要經那個 id 用 span `future`）。這兩個拒絕不要照做在真實資料上；
      經那種場次的 id 直接做的 span `this`／`future` 寫入與刪除，量到的 store 行為記在 #550；
    - 加原地修改那一場自己的那一天：iCloud 上那天有規則帶回來的場次，查找找到它，呼叫照常執行（span `future` 會寫到或刪掉
      那一天起的場次，只在拋棄式日曆上做）。

非 iCloud 來源（有 Google 或 Exchange 帳號時）：在該來源的拋棄式日曆做第 1 格的前半（三個拒絕與照訊息的 span `this`）。
若回的仍是 `Event not found`，記下 `list_events` 顯示的 id 形狀回報：不是 `<系列 id>/RID=…` 的 id 這次的搜尋找不到。

紀錄（`fc079df7`、`d4bdfebf` 與 `022f2b92` 的拒絕答案全文在 #532 的裝置紀錄，`022f2b92` 的時區讀取那一段是表格；`2a70988d` 那一則
只有摘要，答案全文沒有貼出；下面只寫 build 與量到的事）：

- `fc079df7`（2026-11-14，第三輪修正，紀錄在 #532 的 2026-11-16 那一則）：第 1 到 11 格與第 13 格。這些格在縮小那一輪改了訊息、
  拿掉了以原本那一天找到的部分，所以拒絕的答案不再沿用；照訊息直接經場次 id 做的呼叫量的是 store 的行為（這次沒有改那條路），
  第 6 格的路也沒有改，這些量到的事照舊有效：第 2 格（往後移、往前移，用它的 id 帶 span `future` 刪除都只剩第 1、2 場，切點跟著
  原本的日期）、第 8 格（#549 的刪除結果）、第 10 格（12-21 的場次移到 12-29，經它的 id 改標題：12-07、12-14 是舊標題，12-28、
  12-29、01-04、01-11 是新標題；同形狀的刪除只剩 12-07 與 12-14；往前移到 12-13，12-07、12-14 是舊標題，12-13、12-28、01-04、
  01-11 是新標題）、第 11 格（`split`，搬過去的事件保留 America/Los_Angeles）、第 13 格經場次 id 的 #550 量測。
- `d4bdfebf`（2026-11-13 到 14，第二輪修正）：A2（第 8 格的 span `future` 更新：12-31、01-02、01-07、01-14 改了，12-10 與
  12-17 沒改）。
- `022f2b92`（2026-11-13）：第 11 格的補充（#548 之後加量）。系列在 America/New_York（週一 20:00，臺北是週二），第 3 場原地改標題、第 4 場
  設成 Europe/London。寫入的 process 在主機時區（Asia/Taipei）做一次、在 `TZ=America/Los_Angeles` 下再做一次（各用新的系列）；
  每次都由主機時區、`TZ=America/Los_Angeles`、`TZ=UTC` 三種 process 各讀兩輪（剛改完、70 秒後）。12 次讀取乘以兩種寫入，
  結果都一樣：沒改過的場次與原地修改的場次回報 America/New_York（系列的時區，不是主機的），設過時區的回報 Europe/London。
  搬移列的拒絕印出的日期照著填，在主機時區與 `TZ=America/Los_Angeles` 的 process 下都 `split`，搬過去之後時區不變。這是
  iCloud；Google 上這種場次回報的時區在不同次執行之間不一樣（#548，原因還沒分開）。讀場次時區的 `Reading.init`、印日期的
  `ownDay` 與搬移列的分支在之後的 build 沒有改。
- `2a70988d`（2026-11-16，縮小那一輪的簽章 release build，紀錄在 #532 縮小那一輪的 Implementation Complete 補充）：
  第 1 格（三個拒絕都給出 `list_events` 顯示的 id、什麼都沒寫；照訊息經那個 id 的 span `this` 改 `notes` 成功；經那個 id 的
  span `future` 改 `start_time` 被 #416 拒絕，改 `title` 被接受，第 3 場起都改了、前兩場沒改；對該場次 span `this` 改
  `start_time`、系列 id 加第 4 場的日期 span `future` 改 `start_time` 都成功；對照照舊成功）、第 2 格（兩個拒絕；照訊息
  span `this` 刪掉第 3 場；另一個系列經那個 id 帶 span `future` 刪除，只剩第 1、2 場）、第 3 格（被拒絕的那一列沒搬，同一次呼叫的
  另一列 `in_place`；照訊息 `split`）、第 4 格（用它被移走的那一天：`update_event` 的 span `this`、`delete_event` 的 span `this`
  與 `future` 都回 `(no occurrence on 2026-12-21)`，搬移列回 `No occurrence of this event falls on occurrence_date.`，什麼都沒寫；
  用它現在開始的那一天：`update_event` 與搬移列都拒絕並給它的 id；照搬移的訊息 `split`）、第 5 格（#534 的衝突錯誤；沒改過的
  場次照舊回原本的衝突；已刪的場次 `skipped`；移到排除日上的同一句；移走的那天 `skipped`；`create_events_batch` 一列帶衝突錯誤、
  另一列建立）、第 7 格（同一天兩個：四種呼叫都列出兩個、依開始排序；沒改過的場次照舊解析；被刪的那天回找不到；全天系列在主機時區
  與 `TZ=America/Los_Angeles` 都是原地修改的那天與現在那天拒絕、移走的那天找不到；第一場被刪掉的系列拒絕並給 id；四年的每日系列上
  被拒絕的呼叫 0.27 秒）、第 8 格的訊息（隔天與它被移走的那一天找不到，現在那一天拒絕，span `future` 的刪除帶 #549 那一句、更新寫出
  兩個方向與 #550）、第 9 格（現在那一天的 `update_event` 與 `delete_event` 拒絕，被移走的那一天找不到）、第 11 格（搬移列印出
  場次自己時區的那一天 2026-12-20 並註明，照著做 `split`，搬過去的事件仍是 America/Los_Angeles）、第 12 格的 stdio 部分證據
  （三個都回帶那個 id 的拒絕，另一個 `--cli` process 讀回什麼都沒寫）。每一則拒絕訊息裡的日期只有要求的那一天與場次的開始（第 11 格
  另有場次自己時區的那一天），沒有一則說場次原本在那一天。沒有在這個 build 上重做：第 2 格往後移、往前移的刪除、第 6 格、第 8 格
  照訊息做的兩步、第 10 格與第 13 格；這些量的是經場次 id 的 store 行為、沒改的路，或需要舊 build，沿用上一條。

沒做、沒量過（都不擋這一節的其他格）：

- Google 上被修改場次回報的時區不穩定（#548）：搬移列印出的日期是照場次回報的時區算的，在那裡是否每次都被接受沒有量過。
- 非 iCloud 來源（Google 與 Exchange 都沒有為這次改動跑過）。
- 出版的 binary：出版前用出版的 binary 重做第 1 到 11 格與第 13 格（第 13 格給時區的那一步仍要用舊 build 或 Calendar.app），
  並在重啟後的 session MCP 上做第 12 格。
- 第 12 格（常駐 process）在 session MCP 上沒有做過；上面的 stdio 紀錄只是部分證據。
- #534 的排除檢查在沒有時區的系列上：沒有裝置格，只有純函式測試。
- 第 13 格那種系列裡，規則的場次沒有回來的來源（原地修改那一場自己的那一天查找落空時）的訊息：沒有量過，只有純函式測試。
- id 不是 `<系列 id>/RID=<數字>` 形狀的被修改場次（沒有量到過這種來源）：#532 的搜尋找不到它，#534 的排除檢查也偵測不到它。
- 被移到別天的場次：用它被移走的那一天來指是指不到的，回應的是那一天開始的東西（系列沒有場次在那一天開始時回找不到，#574），這是限制，不是量到的缺陷；讀它原本的時段是 #539 的範圍。

結果記在 #532。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#532` 的都是 0；**至少一小時後再查
一次**：iCloud 曾把刪掉的拋棄式日曆空著帶回來（#416 一節記過 2026-11-05 的一次，新的 id、空的；2026-11-16 又出現一個空的 `#532 L`），
有的話依 id 再刪一次並記下來。計數只代表計數的那一刻。

## Release gate：整個系列刪除的預告（#539）

**#539 維持開啟。** 整個系列刪除的擷取與 undo，以及單一場次刪除和 split move 來源的 #321 時段檢查沿用 `main`。非全天場次的 `/RID=` 讀成時刻，全天場次則依本地日期讀取。系列沒有時區時做的修改，如果記錄的時段和重建後實際列出的場次不符，整個系列的 undo 就不套用記錄的例外。PR #558 加入刪除時的預告（`undo_note`、`rules_alone_on_undo`）並更新 #541 的 `clear_timezone` 說明。預告以可確認的第一場和重複規則推算各個視窗的場次，undo 時列出的場次可能不同。沒有預告時，undo 仍可能只依規則重建。Dry run 遇到同系列或無法辨識系列的成功前列時略過預告，每次呼叫最多增加 16 次儲存服務列舉。

版本打 tag 前，從待發行的 commit 編譯 release binary 並用 Developer ID 簽章。只用本次建立、名稱含 `#539` 的拋棄式 iCloud 行事曆。每格只啟動該 binary 的一個獨立 stdio 程序，刪除與 undo 都在同一程序執行。設定與篩選讀回可用該 binary 的 `--cli`。系列每週一次，第一場是 2027-01-04 10:00，建立時用 `timezone: Asia/Taipei` 與 `end_date` 2027-02-16 23:00（如果測試日期變動，用同樣的相對間隔往後移）。「說明」指回應的 `undo_note` 以 `Undo is expected to bring this series back from its rules alone: ` 加上件數開頭，dry run 的列以 `Undo of this row would be expected to bring the series back from its rules alone: ` 開頭。

1. **E1**：第 3 場改標題，再用系列 ID、span `all` 把整個系列往後移一小時。以 `delete_event` span `all` 刪除，預期說明列出 1 筆，undo 回應只依規則重建。
2. **E2**：同 E1，但以 `delete_event` span `future`、`occurrence_date` 為移動後的第一場（11:00）刪除。預期說明列出 1 筆，undo 回應只依規則重建。
3. **E3**：以 span `all` 清除時區，再改第 3 場標題。以 `delete_event` span `all` 刪除，在時差為 `+08:00` 的測試主機預期說明列出 1 筆，undo 回應只依規則重建。
4. **E4**（對照）：第 3 場改標題，時間維持原時段。以 `delete_event` span `all` 刪除，預期沒有說明，undo 套用例外並寫回 1 筆獨立事件。
5. **B1**：同 E1。以 `delete_events_batch` dry run 查 `[系列 ID]`，預期有說明。確認第 3 場自己的 id 與篩選列出的 id 相同，再查 `[第 3 場自己的 ID, 系列 ID]`，預期兩列都沒有說明。實際刪除同兩列時，預期兩列都刪除且沒有 `rules_alone_on_undo`。
6. **B2**：同 E1，但以 `delete_events_batch` 刪除 `[系列 ID]`。預期 `rules_alone_on_undo` 列出該列與 1 筆說明，undo 回應只依規則重建。
7. **E5**（對照）：第 3 場用 span `this` 刪除，再以 `delete_event` span `all` 刪除整個系列。預期沒有說明，undo 套用例外，第 3 場維持刪除。

在 E1 至 E5 與 B2 比對刪除預告和實際 undo 回應。任一格不一致時，停止後續測試並記錄該格差異。依 ID 刪除本次建立的日曆，仍要完成清理。接著用 `--cli` 篩選查詢兩次，間隔至少一分鐘。複查只查詢本次建立的拋棄式行事曆名稱，記錄仍可找到的名稱、數量及時間。版本打 tag 前的結果記在 #539，列出建置 SHA、簽章、各格的預告與 undo 回應，以及兩次清理複查。

本輪建置 SHA、簽章、逐格結果及清理時間記在 [PR #558](https://github.com/PsychQuant/che-ical-mcp/pull/558) 的 **Verify-fix (round 7)**。E3 的 UTC 結果由固定時差的單元測試檢查。Opaque ID 與其他提供者未納入這批裝置量測。儲存層矩陣採用共用解析結果及重建場次，15,696 格中有 2,324 格兩邊都未執行 undo。鏈式測試共用 occurrence origin 的讀法與擬定的刪除後狀態。


## Release gate：delete 的 undo 之後較舊的紀錄（#538）

#538 讓 delete 的 undo 重建項目之後，較舊的 undo 紀錄跟到新的 ID（`DeleteUndoFollow.decision`、`undoDeletedEvent(removedID:)`、
`restoreDeletedReminder(removedID:)`），單獨改過的場次被寫回成獨立事件的系列則標記紀錄（`UndoRecord.seriesNotFollowed`）。
純邏輯、history 與經 handler 的事件臂有單元測試；2026-11-16 用 repo 內 build 的簽章 release binary 在 iCloud 以每個順序一個 stdio
process 做過第 1 到 5 步（結果記在 #538 的 Implementation Complete），2026-11-17 用第一輪 verify 修正後的 build 做過第 1、3、4、6、7 步
與第 8 步（結果記在 #538 的 Verify-fix）。undo 是 stateful，`--cli` 走不到（見上表），所以**出 #538 的那個版本打 tag 之前**，在重啟後的
session MCP 上（行為探測確認是新 binary 之後：`delete_reminder` 的 undo 在標題之後給出 ` (new ID: …)`），只用名稱含 `#538` 的拋棄式
日曆與清單，再做一次：

1. `create_event` 一次性事件 → `delete_event` → `undo`（回應帶 new ID）→ `undo`：`Undone: removed created event`，`--cli` 讀回日曆是空的。
2. `create_event` → `update_event` 改標題 → `delete_event` → `undo` 三次：第二次還原標題，第三次刪掉事件。
3. 每週 4 次的系列，在 session 上 `create_event` 建立 → 用 `--cli` 單獨改一個較後場次的標題（span `this`）→ session：先 `list_events`
   （只列這個拋棄式日曆），確認 session 看得到改過的標題；看不到就停下來，這一步不算數（跨 process 的寫入沒傳到長駐 process 的 store，
   見 #287、#263 第 8b 步與 #511 第 3 步的同一個檢查；這時 delete 會把例外記成 0 個，undo 走跟隨而不是標記）→ session：`delete_event`
   span `all` → `undo`：結尾是 `Older undo entries of this series were not moved to the recreated series, because 1 of its occurrences …
   An undo of such an entry that is not found will answer that, and the entry can only be given up with discard_id.` → `undo`：
   `Cannot undo: the recurring event '…' was deleted and then recreated by an undo as a new series, … so the series this entry names no
   longer exists. …`，什麼都沒寫，`undo_history` 最上面仍是 `Created event` → `discard_id` 移除。改的場次不要用第一場（#377、#416 的拒絕
   會先出現）。
4. `create_reminder` → `delete_reminder` → `undo`（標題之後給出 new ID）→ `undo`：刪掉重建的提醒事項。
5. 每週重複的提醒事項 → `complete_reminder`（滾到下一個場次）→ `delete_reminder` 刪下一個場次 → `undo` 三次：第一次重建、第二次以 #204
   的訊息丟棄完成紀錄、第三次 create 紀錄（已跟上）以 `due_date` 等欄位拒絕並保留。
6. 提醒事項的 batch（#538 fix 1，R2：識別碼在移除之前讀）：`create_reminder` 兩筆 → `delete_reminders_batch` 刪這兩筆 → `undo`：
   `Undone batch (2 operations)` → `undo` → `undo`：各刪掉一筆重建的提醒事項，較新的先，`--cli` 讀回清單是空的。
   這一步在 R2 修正之前的程式上也會通過（#559 的 G38，#574），所以是回歸檢查，不是讀取順序的證據；識別碼在移除之前讀這件事只由 source pin
   固定（`DeleteUndoFollowWiringTests.testTheRecordSitesReadTheRemovedIdentifierBeforeTheRemoval`）。
7. 第 3 步的形狀換成 batch（R1）：系列在 session 上建立，`--cli` 改較後場次的標題，session 的 `list_events` 確認看得到 → session：
   `delete_events_batch`（`event_ids` 帶系列 ID，span `all`）→ `undo`：`Undone batch (1 operation)`，結尾是 `Older undo entries of a
   recurring event this batch recreated were not moved to its recreated series, because 1 of its occurrences …` → `undo`：第 3 步的
   flagged 文字，什麼都沒寫 → `discard_id` 移除。
8. undo 能還原的整串修改（#263，R4）：在 session 上建每週、`occurrence_count` 4 次的系列（2026-11-17 做過 #263 的形狀，#538 的裝置紀錄沒有寫出那次的規則，#559 的 G23、#574） → `update_event` 用系列 ID、span `all` 只改 `title`
   （`undo_history` 標成 `whole series; undo restores its title`）→ `delete_event` span `all` → `undo`（重建，沒有獨立事件）→ `undo`：
   #263 的紀錄沒有跟上，回答 not found、紀錄保留 → `discard_id` 移除 → `undo`：create 紀錄（已跟上）以 `title` 拒絕並保留（重建的系列
   是修改後的標題）→ `discard_id` 移除，系列用 `--cli` 刪掉。

另外記錄、不算通過條件的：有 Google 拋棄式日曆時，第 1 步帶一個鬧鐘做一次：#317 量到重建後的鬧鐘讀回不同，第二次 undo 預期以 `alarms`
拒絕；鬧鐘讀回相同時刪掉事件，兩種都記下讀回的鬧鐘。

沒有證據到達的（#538 fix 1，F20）：經 stand-in 整串刪除（系列第一場被刪掉之後再刪整個系列，#326）時，delete 紀錄記的是系列的 ID、
不帶 `/RID=`，這件事只有 source pin（mutation M32），記憶體 store 做不出 `EKEvent` 的 stand-in，上面的步驟也沒有這個形狀；
這一節的形狀之外它沒有被量過。

結束後刪掉拋棄式日曆與清單，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#538` 的都是 0。

## Release gate：跳過午夜當天的全天日期（#546）

使用待發行版本的 Developer ID 簽署版 `--cli`，只操作為本次驗證建立、名稱含 `#546` 的拋棄式行事曆。寫入時將伺服器程序設為 `TZ=America/Havana`。日期均為 2028 年 3 月。記錄版本、來源、回應與立即及延遲讀回。所有 `list_events` 讀回（含 Taipei 程序）都須帶本次建立的拋棄式行事曆 `calendar_name`。Havana 程序預設顯示時區下，單日 03-12 預期顯示 `03-12T01:00:00` 至 `03-12T23:59:59`（`03-12T05:00:00Z` 至 `03-13T03:59:59Z`）。另以 Taipei 程序預設顯示時區讀取，記錄 EventKit 回傳的起訖是否隨程序時區改變。曾量到浮動單日在 Taipei 程序讀回為 03-12 一天。若在 Havana 程序加 `display_timezone: Asia/Taipei`，同一組校正後的 UTC 起訖會顯示為 03-12 13:00:00 至 03-13 11:59:59。

| 發行案例 | 呼叫 | 核對項目 |
|---|---|---|
| G1 建立 | `create_event` 全天，起訖皆為 03-12 | 03-12 |
| G2 更新 | 建立全天 03-01，更新起日為 03-12、排他訖日為 03-13 | 03-12 |
| G3 只改起日 | 全天，`start_time: "2028-03-06"`、`end_time: "2028-03-08"`（排他）；只把起日改為 03-12 | 03-12 至 03-13 |
| G4 轉全天並給日期 | 定時 03-02 10:00 至 11:00，更新 `all_day: true`、起日 03-12、排他訖日 03-13 | 03-12 |
| G5 只轉全天 | 定時 03-12 10:00 至 11:00，更新時只設 `all_day: true` | 03-12 |
| G6 排他訖日與批次 | 全天 03-11、排他訖日 03-12，分別以單筆與批次建立；另建同日起訖均為 03-12 的批次項目 | 前者 03-11，後者 03-12。批次部分限隔離帳號 |
| G7 部分更新 | 各自建立 03-12 的單日全天事件，第一筆只把起日改為 03-15，第二筆只把訖日改為 03-14；另將起日 03-11 的事件只改訖日為 03-12 | 03-15 一天、03-12 至 03-13、03-11 一天 |
| G8 批次刪除預覽 | 建立 03-12 的全天事件，以識別碼與日期範圍執行 `delete_events_batch` 預覽 | 顯示校正後的起訖，事件仍在。加跑 03-13 範圍並記錄是否選到 03-12，因為選取依儲存值 |
| G9 一般日期 | 單日全天 03-04 只更新起日為 03-04；定時 03-04 22:00 至 03-05 02:00 更新 `all_day: true, start_time: "2028-03-04"` | 03-04 一天、03-04 至 03-05 兩天 |
| G10 轉回定時 | 建立 03-12 的單日全天事件，更新時只設 `all_day: false` | 更新以原始起訖規劃，記錄轉換後的讀回 |
| G11 選擇與排除場次 | `update_event` 以 `occurrence_date: "2028-03-12"` 更新從 03-11 10:00 起每天重複的系列中 03-12 定時場次的標題。另建每天重複、總共兩場且首場為 03-13 00:30 的系列，送同一個 03-12 選擇。用 `create_event` 建另一個從 03-11 10:00 起每天重複的系列，在重複規則指定 03-12 排除日期 | 第一個更新只改 03-12 場次。第二個更新回找不到，讀回確認 03-13 00:30 場次未變。排除日期可剖析，讀回沒有 03-12 場次。限隔離帳號 |
| G12 複製與拆出場次 | `copy_event` 複製 03-12 全天事件；`move_events_batch` 用純日期、帶位移的日期時間、場次識別碼搭配必要日期拆出 03-12 全天場次。每個指定方式都須能依儲存值找到同一個來源場次 | 已知形狀的複製與拆出場次均回 #568 拒絕，來源與目的事件不變。拆出場次限隔離帳號 |

G6 的批次建立在 #590 之前的 binary 上會跨行事曆搜尋相似事件（`similar_events`）。G11 與 G12 的場次查找也會跨行事曆搜尋。缺少隔離帳號時，略過表中標示的部分並記錄為未執行，核對測試替身與接線測試。G 編號屬這份發行檢查表，可用案例名稱對照 PR 量測。

若隔離帳號可建立 Google 拋棄式行事曆，先做 G5 並讀回起訖，再做 G1 至 G4。原始量測中 G5 的 Google 起日為 `2028-03-12T04:00:00Z`，依程序時區校正後預期為 `2028-03-12T05:00:00Z`。原始量測中對應 G1 的呼叫遭拒。iCloud 原始形狀是 01:00 到隔天 00:59:59。Google 形狀在這一輪由測試資料覆蓋。

#546 原始量測表第 6 列的定時事件於轉成全天前，訖值讀回已少一小時；哪一層造成縮短仍待釐清（#566）。#568 繼續追蹤如何複製並保留原日期，以及復原與比對的限制。

結束後依識別碼刪除本次建立的拋棄式行事曆，再用同一批識別碼呼叫一次 `delete_calendar`。找不到代表該識別碼已清除。iCloud 曾以新識別碼帶回剛刪除的行事曆（見 #416），所以另在隔離測試帳號以 `list_calendars`（`type: event`）查兩次，間隔至少一分鐘。每次在輸出前依本次建立的完整測試名稱篩選，只保留命中數與本次命中的測試名稱。兩次均為零才通過清理檢查。

## Release gate：全天場次經自己的識別碼帶原日（#543）

#543 的比對（`OccurrenceDateMatch.answer`）是純函式，有兩組測試：
- 五個主機時區（UTC−11 到 UTC+14）；
- 格子表（`OccurrenceDateMatchCellTests`）：主機 × 系列 × 場次形狀 × 系列讀不讀得到，每一格都和 `main` 的檢查比對。

`occurrenceDateAnswer` 只讀場次資料，接線由 `OccurrenceDateMatchWiringTests` 驗證。現有全天旗標無法確定 00:00 UTC 的
`/RID=` 如何編碼。比對先檢查開始日。若開始日檢查未通過，UTC 曆日與既有瞬間讀法都符合才接受原日，只有一種符合時以原日無法確定為由拒絕。
拒絕訊息會列出比對所用的開始日期（全天用主機時區，計時用場次時區，沒有時區則用主機時區），也可省略 `occurrence_date`。

議題 #543 維持開啟，追蹤下列情況：

- UTC 以西的移動後全天場次，原日仍被拒絕，理由改為原日無法確定。
- 原本只通過瞬間檢查的 00:00 UTC 原日，在開始日檢查也未通過時新增拒絕。例如單獨移動從 19:00 EST、20:00 EDT 或 16:00 PST 開始的計時場次，
  或傳入等於 recurrence ID 的明確瞬間、該瞬間在請求時區落在不同於 UTC 的曆日。
- 從 main 繼承的錯日接受包括帶時區的全天場次在主機曆日通過午夜檢查，以及全天開始瞬間相等時跨時區接受另一個曆日。

下列裝置格中，被拒絕的呼叫什麼都不寫。接受的 `update_event` 探測只寫 `notes`；接受的 `delete_event` 探測會刪掉識別碼指的那一場。這些都是 stateless 的，所以用 `--cli` 做（見上表），不用 AppleScript、不用 session MCP，而且只在名稱含 `#543` 的拋棄式日曆上做。

準備系列時，`findOccurrence` 目前會跨日曆列舉當天的活動（#573）。重跑這些步驟需要只有測試日曆的獨立環境。

**每一步的 setup 都在主機時區（Asia/Taipei）下跑**，包括建立、移動、改成全天或計時、`list_events`。只有被檢查的那次呼叫照步驟寫的 `TZ` 跑。setup 的 `start_time`／`end_time` 是在 process 時區讀的。

場次自己的識別碼：移動之後，在拋棄式日曆上用 `list_events` 讀出那一場的 `id`（形如 `<series id>/RID=…`）。

2026-11-22 的 iCloud 量測使用 Developer ID 簽章的 release build。第 1 步為 A，第 2 步為 C，第 3 步為 B，均使用
`d33e0988`。A 另有 `041a5b5f` 的舊版對照。第 4 步為 D，使用 `15c6cca5`。
下列步驟列的是目前預期。第 1、2 步最後規則在 UTC 以西的拒絕結果只經單元測試驗證，尚無裝置量測。

1. 全天每週 ×3 的系列（2026-12-21 起）：
   - setup：`update_event` span `this`、`occurrence_date` 2026-12-28、`all_day: true`、`start_time`／`end_time` 2026-12-30，把那一場單獨移到 12-30。讀回的 `/RID=` 是 2026-12-28 00:00 UTC。
   - 經它自己的識別碼、span `this`、帶 `notes`：
     - `TZ=America/Los_Angeles`：12-27、12-28 都因原日無法確定而拒絕，12-29 以原本的理由拒絕，12-30 `updated`；
     - 主機時區（Asia/Taipei）：12-28 `updated`，12-27 被拒絕。
   - 歷史對照：`d33e0988` 在洛杉磯接受 12-28；PR #558 的 `041a5b5f` 曾接受 12-27、拒絕 12-28。
     後者的 `FirstRemainingOccurrence.swift`、`OccurrenceDay.swift`、`UndoPostStateGuard.swift` 與當時的 `main` 相同。
2. 同樣形狀的新系列，經那一場自己的識別碼、span `this` 呼叫 `delete_event`，`TZ=America/Los_Angeles`：
   - 12-27 和 12-28 都因原日無法確定而拒絕，讀回那一場還在；
   - 12-30 `deleted`，只刪掉那一場（12-21、01-04 兩場還在）。
   - 歷史對照：`d33e0988` 曾在相同條件下接受 12-28，只刪掉該場次。
3. 計時每週 ×3 的系列（07:00–08:00、`timezone` `Asia/Taipei`），同樣把 12-28 那一場以 `all_day: true` 單獨改成全天：
   - 讀回的 `/RID=` 是 2026-12-27 23:00 UTC，是瞬間，不是浮動日期。
   - 主機時區下 12-28 `updated`，12-27 被拒絕。
   - 那一場落在 12-29 到 12-30 兩天，不是要求的 12-30 一天。這另開了 #564，不在這裡處理，所以這一列的 12-30 被拒絕。
   - #564 之後，這一步的 setup（對有時間的場次用 span `this` 寫 `all_day: true`）會被拒絕、什麼都不寫，所以用含 #564 的 binary 做不出這個形狀；只能由其他 client（例如 Calendar.app）把那一場改成全天，或用 `37f94bd6` 之後、#564 之前的 binary 做 setup（更早的 binary 經 `occurrence_date` 會讀所有日曆，#573）。
4. 全天每週 ×3 的系列，setup 用 `update_event` span `this`、`occurrence_date` 2026-12-28、`all_day: false`、`start_time` 2026-12-30T10:00:00-08:00、`end_time` 11:00、`timezone` `America/Los_Angeles`，把那一場單獨改成計時，並用 `list_events` 讀回它的 `timezone`。之後經它自己的識別碼、span `this`、帶 `notes`：
   - 讀回的時區須為 America/Los_Angeles。若讀到其他時區或 setup 被拒絕，記下值及回應，這一步不算數。
   - 各程序時區分別呼叫三次，前兩次預期以原日無法確定為由拒絕，並列出實際讀回的開始日期，第三次預期 `updated`。比對使用場次的時區，因此預期結果相同。
   - 2026-11-22 的 D 格讀回 `/RID=` 為 2026-12-28 00:00 UTC、時區為 America/Los_Angeles，開始時間為 2026-12-30 18:00。
     要求的時間是 10:00，兩者相差 8 小時，另由 #570 追蹤。下表的開始日採用該次讀回的 12-30。

     | 程序時區 | `occurrence_date` | 目前預期 | `15c6cca5` 歷史紀錄 |
     |---|---|---|---|
     | America/Los_Angeles | 12-27 | 原日無法確定，拒絕並給開始日期 | 拒絕，原日無法確定 |
     | America/Los_Angeles | 12-28 | 原日無法確定，拒絕並給開始日期 | 拒絕，原日無法確定 |
     | America/Los_Angeles | 開始日（12-30） | `updated` | `updated` |
     | Asia/Taipei（主機） | 12-27 | 原日無法確定，拒絕並給開始日期 | 拒絕，原日無法確定 |
     | Asia/Taipei（主機） | 12-28 | 原日無法確定，拒絕並給開始日期 | 拒絕，原日無法確定 |
     | Asia/Taipei（主機） | 開始日（12-30） | `updated` | 未記錄 |

   - 歷史量測另在 America/Los_Angeles 傳入 12-29，以 #416 原本的理由拒絕。讀回時只有 12-30 那次寫入 `notes`。

**出版前**：用出版的 binary 重做下列各列（對照組不必重做）：
- 第 1 步的六列：`TZ=America/Los_Angeles` 四列，主機時區兩列；
- 第 2 步的三列；
- 第 3 步的兩列：主機時區下 12-28 `updated`、12-27 被拒絕（setup 要照第 3 步說的方式做，#564 的 binary 會拒絕它）；
- 第 4 步。

**沒有做過、也不擋 tag 的**：
- span `future`：兩個工具走同一個比對；
- 系統時區本身在 UTC 以西的 Mac：`TZ` 只移動 server process；
- iCloud 以外的來源；
- `/RID=` 只在外部識別碼上的場次；
- 帶時區的全天場次與跨曆日的全天瞬間相等案例；
- 移動後仍為計時的 00:00 UTC 時段及等於 recurrence ID 的明確瞬間請求；
- 場次單獨修改之後系列才在全天與計時之間轉換，以及轉換時 store 會不會重寫 `/RID=`。

結束後依 id 刪掉這次建立的拋棄式日曆，再隔一分鐘以上分兩次確認已記錄的 id 都找不到。只查這次建立的 id。

## Release gate：重試的比對是系列被單獨修改過的第一個場次（#544）

#544 的選擇（`ExclusionRetryTarget.resolve`）是純函式，`createEvent` 的接線由 `ExclusionRetryTargetWiringTests` 釘住。只有比對到的是系列原地被單獨修改過的第一個場次
（`/RID=` 讀出的原時段、它的開始時間，以及系列物件自己的第一個時段（`occurrenceDate`，沒有就用 `startDate`）都等於請求的開始時間，差一秒以內），而且 `/RID=` 前面那段識別碼讀到的系列物件（`storedEvent`，不 refresh）有重複規則、標題等於請求的標題時，
才對那個系列檢查；其他被單獨修改過的場次一律回「沒有檢查」的錯誤、什麼都不寫（PR #582 verify 第一、二輪）。依賴只在裝置上量過的事：第一個場次被單獨修改過之後，那個系列物件仍回報重複規則與標題。
重試什麼都不寫，是 stateless 的，所以用 `--cli` 做（見上表），不用 AppleScript、不用 session MCP，只在名稱含 `#544` 的拋棄式日曆上做，每種形狀一個日曆。
這一節的 setup（`update_event` 帶 `occurrence_date`、帶排除日的 `create_event`）與帶排除日的重試，經 `findOccurrence`／`dayReadings` 查當天；在 #573 之前的 binary 上，這兩個查詢讀當天所有行事曆。PR #589（#573）已合併，這兩個查詢現在只讀系列物件的日曆（`OccurrenceLookup`），所以用含 #589 的 binary 時，每一列的 setup 與重試都只讀拋棄式日曆，可以在裝置上跑；含 #589 之前的 binary（下面記錄裡的 `main` 與各版都是）會讀當天所有行事曆，**不要**拿它在裝置上對照，各列括號裡 `main` 的結果是當時記下的，不再重跑。`create_events_batch` 一律不上裝置。

**出 #544 的版本打 tag 之前**，用出版的 binary（含 #589）重做下面十三列（第 5 列已移除）。每一次 `create_event` 重試，前後各 `list_events` 一次（帶 `calendar_name`，只列那個拋棄式日曆），兩次要相同；第 14 列至多四次重試，各自一組。第 1 到 13 列的範圍是形狀裡最早一場前七天的 00:00，到形狀建好的系列與請求的系列裡最晚一場後七天的 00:00（請求不帶重複規則時只看建好的系列），兩次相同。

形狀 A（第 1 到 5 列）：每週一次、共六場、時區 Asia/Taipei 的系列，建立時排除第五場。

1. 還沒改任何場次時，同標題、同開始時間、排除第五場：`skipped`，`id` 是系列的識別碼。
2. 接著用 span `this` 只改第一場與第四場的 `notes`；`list_events` 讀回時，第一場與第四場的識別碼是 `<series id>/RID=…`，其餘是 `<series id>`。同樣的重試：`skipped`，`id` 是系列的識別碼
   （`main` 回衝突，指名第一場的識別碼與第五場的日期）。
3. 排除第五場與第三場（沒改過、還在）：衝突，指名系列的識別碼與第三場的日期。
4. 排除第四場（被單獨改過）：#534 的那句，指名系列的識別碼與第四場的日期。
5. （已移除：`create_events_batch` 的這一列不再在裝置上跑，因為 batch 的路徑在 #590 之前會讀其他行事曆（`similar_events` 的搜尋）；batch 由 handler 測試與 wiring pin 涵蓋。）

形狀 M（第 6 列）：同標題、每週六 10:00、共六場的舊系列，用 span `this` 把第二場移到下一個週一 10:00。

6. 以那個週一為開始、每週一、共四場、排除第三個週一的新系列：「沒有檢查」的錯誤，指名被移動的場次，不是 `skipped`（`main` 回衝突；第一版回 `skipped`，`id` 是舊系列）。

形狀 R（第 7 列）：另一個標題、每週一 10:00、共三場的系列，用 span `this` 把第二場的標題改成新系列的標題。

7. 以那一天為開始、新標題、每週、共四場、排除第三週（舊系列在那天沒有場次）：「沒有檢查」的錯誤（`main` 回衝突；第一版回 `skipped`，`id` 是另一個系列）。

形狀 F（第 8 列）：另一個標題、每週一 10:00、共三場的系列，用 span `this` 把**第一場**的標題改成新系列的標題。

8. 以那一天為開始、新標題、每週、共四場、排除第四週：「沒有檢查」的錯誤（系列物件讀出的是系列自己的標題；`main` 回衝突）。

形狀 L（第 9 列）：同標題、每週一 10:00、只有兩場的舊系列，用 span `this` 只改第二場的 `notes`。

9. 以第二場那天為開始、每週、共四場、排除第三週：「沒有檢查」的錯誤（系列的第一個時段早一週；`main` 回衝突，verify 第一輪的版本回 `skipped`，`id` 是舊系列）。

形狀 D（第 10、11 列）：全天、每週一次、共六場的系列，建立時排除第五場，再用 span `this` 只改第一場的 `notes`，寫成 `#544 shape D`。建立的呼叫不帶 `notes`，所以第 10、11 列照建立的呼叫做的重試也不帶。

10. 同樣的重試：`skipped`，`id` 是系列的識別碼。
11. 排除第五場與第三場：衝突，指名系列的識別碼與第三場的日期。排除日照這個順序寫，第五場在前：檢查照請求的順序、停在第一個還在的排除日，順序反過來時，建立時沒有排除掉第五場的形狀 D 也會回指名第三場的衝突，看起來和預期的結果一樣。

形狀 W（第 12 列）：同形狀 A 的系列，用 span `this` 把第一場往後移 20 秒。

12. 同樣的重試：「沒有檢查」的錯誤（`main` 回衝突）。

形狀 O（第 13 列，#591，沒量過）：同標題、每週一 10:00、共三場的舊系列，用 span `this` 刪掉第一場，再用 span `this` 只改第二場的 `notes`。

13. 以第二場那天為開始、每週、共四場、排除第三週：預期回「沒有檢查」的錯誤，什麼都不寫。第一場被刪之後，store 怎麼呈現被原地修改的第二場沒有量過：重試比對到的事件，以及 `/RID=` 前面那段識別碼讀到的系列物件（`storedEvent`），都可能讀成第二場。比對到的事件帶 `/RID=`（或是 detached）時，系列物件讀到原本第一場的時段、讀不出重複規則、或讀出另一個標題，都不檢查，回應分不出是哪一個原因；只有它同時有重複規則、標題等於請求的標題、而第一個時段（`occurrenceDate`，沒有就用 `startDate`）是被原地修改的第二場的時段（等於請求的開始時間）時，才會回 `skipped`，`id` 是舊系列的識別碼（`ExclusionRetryTargetTests.testALaterOccurrenceEditedInPlaceIsNotChecked` 的第三個斷言：系列物件的第一個時段在請求的開始時間 0.5 秒內時就對它檢查）。比對到的事件不帶 `/RID=`、不是 detached、而讀得出重複規則時（系列 id 本身被讀成第二場），重試直接對它檢查（`ExclusionRetryTargetTests.testAMatchWithRulesIsCheckedAgainstItself`），排除的那一週它沒有場次，也回 `skipped`。所以回 `skipped` 分不出是哪一條路，記下回應與重試之前那次 `list_events` 讀到的識別碼。兩種回應都不寫入。回 `skipped` 是缺陷：CHANGELOG #544 說另一個同名系列被原地修改的較後場次不檢查，第 9 列也是這樣定義的。所以回 `skipped` 時這個版本不打 tag，回報到 #591 與 #544。回報時識別碼只寫形狀，照第 14 列的寫法。（PR #582 之前的 `main`（`65722b27`）：推得，沒有量過。它不讀 `/RID=` 前面那段識別碼，只看比對到的事件自己有沒有重複規則。沒有時回衝突，指名比對到的事件的識別碼與第一個排除日；有時在比對到的事件自己的識別碼下查排除的那一週，推得那一週讀不到場次，回 `skipped`。比對到的事件帶 `/RID=`（或是 detached）而讀不出自己的規則時，`main` 回衝突，所以這條路上回 `skipped` 是 PR #582 帶進來的；它讀得出自己的規則時（沒有量過有 store 這樣回報），`main` 推得回 `skipped`。系列 id 本身被讀成第二場、讀得出重複規則時，舊系列在排除的那一週沒有場次，`main` 也回 `skipped`，這條路上的缺陷是 `main` 原本就有的，不是 PR #582 帶進來的。回應分不出是走哪一條，照上面的規則，回 `skipped` 就不打 tag。）

形狀 D 在 +08:00 以外的主機（第 14 列，#591，沒量過）：**需要使用者在場**。第 10、11 列只在 +08:00 的主機做過；這一列要改整台 Mac 的系統時區，由使用者在系統設定的「日期與時間」改，代理不要自己改（不用 `systemsetup`、不用 `sudo`）。開始之前記下原本的設定：是自動設定時區就記「自動」，是固定的時區就把那個時區的名稱也記下來；然後關掉自動。先改成 UTC，做完再改成 America/Los_Angeles。不論成功、失敗、中斷或取消，最後一律照記下的設定還原：原本是自動就重新打開自動，原本是固定的時區就設回記下的那個時區。中途停下時，先還原再做其他事。系統時區是整台 Mac 共用的，量測期間不跑其他測試，也不做其他裝置列，也不讓其他會寫行事曆或提醒事項的工作在跑（長駐的 session MCP、其他代理、排程）。每次 `--cli` 之前先 `unset TZ`，在同一個 shell 跑 `date`，確認印出的是新的系統時區（沒有 `TZ` 時，`--cli` 的 process 讀的也是系統時區）；只在 `--cli` 的 process 帶 `TZ=` 不算，那只改了本 server 讀日子的時區，沒有改到 store。行事曆的 daemon（store 那一側）在系統時區改了之後，會不會照新的時區讀全天事件，沒有量過。每個時區各用一個新的、名稱含 `#544` 的拋棄式日曆（讀回不符而重做時再用一個），重做形狀 D 的建立與第 10、11 列，做完依 id 刪掉。建立與重試的 `start_time` 和 `excluded_occurrence_dates`，以及改第一場 `notes` 那次 `update_event` 的 `occurrence_date`，只寫日期（不帶時刻與 offset），或寫該時區的 00:00；不要照抄 +08:00 那次帶 offset 的字串，那在 UTC 與 America/Los_Angeles 會落在前一天。改第一場 `notes` 的那次 `update_event` 的回答要留著：第 14 列的讀回要看它回的 `action`。兩個時區至多四次重試（讀回兩次都不符的時區不做重試），每次重試各自有一組前後的 `list_events`，每一次都和第 14 列寫的讀回用同一個呼叫（同一個 `calendar_name`、同一個 `start_date` 與 `end_date`、同一個 `detail_level`），兩次要相同；各次不共用一組。

14. 兩個時區各自：第 10 列的重試回 `skipped`，`id` 是系列的識別碼（下面讀回那裡定義的 `<shared id>`）；第 11 列回衝突，指名系列的識別碼與第三場的日期。另外從第 10 列重試之前的那次 `list_events`（帶 `calendar_name`）記下第一場的識別碼裡 `/RID=` 的數字，看是不是那一天的 00:00 UTC；不另外跑沒有限定日曆的讀取。第 10 列重試之前的那次 `list_events` 也是形狀 D 的讀回：帶 `calendar_name`，`start_date` 是第一場前七天的 00:00、`end_date` 是第六場後七天的 00:00，都寫成不帶 offset 的日期時間（只寫日期會讀成 00:00，而範圍只列出與它重疊的事件），`detail_level` 寫 `"standard"`、不帶 `fields`（`summary` 不回 `notes`）。讀回通過只有一種情形，下面每一項都成立：正好五個場次；第五週沒有場次；第一、二、三、四、六週各有一個場次；形狀 D 設定時改第一場 `notes` 的那次 `update_event`（span `this`）回的 `action` 是 `updated`（那次的回答要留著）；讀回裡第一週那一場的 `notes` 是那次寫的 `#544 shape D`，其餘四場都沒有這個值（沒有 `notes`，或是別的值）。讀回通過時，第一場就是第一週那一場，其餘四場就是第二、三、四、六週那四場，兩者一定有定義。各場的識別碼照下面的規則只記形狀，不在通過條件裡：預期第一場是 `<shared id>/RID=…`、其餘四場都是同一個 `<shared id>`；不是這樣時（例如第一場是 `<first prefix>/RID=…`，或第一場的識別碼沒有 `/RID=`，這時也沒有 `/RID=` 的數字可記，記下沒有），記下哪裡不同（照下面只寫形狀的回報規則，連同這個時區之後的結果一起回報到 #591），照樣做第 10、11 列，識別碼的形狀本身不擋 tag。系列的識別碼（這一列開頭與下面說的都是它），是讀回裡其餘四場共有的那個識別碼，回報時寫成 `<shared id>`，不論第一場的識別碼長什麼樣；四場沒有共有的識別碼時，讀回裡沒有系列的識別碼，第 10、11 列的回應照下面分類裡寫明這種讀回的規則處理。讀回不是這樣時（通過條件的任何一項不成立；識別碼的形狀不算），這個時區的這一次不算數：不做第 10、11 列，記下不符的是哪一項（照下面只寫形狀的回報規則，連同這個時區之後的結果一起回報到 #591），依 id 刪掉那個日曆，換一個名稱同樣含 `#544`、字尾不同的拋棄式日曆（`create_calendar` 遇到同名的日曆會回那個既有的日曆），重做一次形狀 D 的整個設定（建立，以及改第一場 `notes` 的那次 `update_event`）與讀回。第二次讀回仍不是這樣時，不做第 10、11 列，照下面的第二類處理。本 server 把全天系列的 `/RID=` 當成那一天的日期、在主機的那一天讀（`ExclusionRetryTargetTests.testAnAllDayFirstOccurrenceIsReadOnTheHostDay` 涵蓋 Taipei、UTC、Los Angeles）。第 10 列回「沒有檢查」的錯誤時（什麼都不寫），原因可能是 `/RID=` 的數字，也可能是系列物件的第一個時段（`occurrenceDate`，沒有就用 `startDate`）不是那一天的 00:00；後者 `list_events` 看不到。記下 `/RID=` 的數字與 `list_events` 讀到的第一場開始時間，回報到 #591。系列的判定不讀排除日，排在排除日的檢查之前，所以第 10 列回「沒有檢查」的錯誤、而且兩次 `--cli` 讀到相同的比對結果與系列物件時，第 11 列也回「沒有檢查」的錯誤，不是衝突。但第 10、11 列是兩個各自的 `--cli` process，各自重新讀 store（以標題與開始時間找重複事件的那次查詢，以及不 refresh 的系列物件），兩次讀到的可能不一樣：第 10 列回「沒有檢查」而第 11 列回衝突，或第 10 列回 `skipped` 而第 11 列回「沒有檢查」時，記下兩次的回應與各自重試之前那次 `list_events` 讀到的識別碼，回報到 #591；這兩種回應擋不擋 tag，照下面的分類。回報到 #591、#544 或交給維護者時，識別碼只寫形狀（`<shared id>`、`<shared id>/RID=…`、`<first prefix>`、`<first prefix>/RID=…`、`unknown` 或其他；`<shared id>` 是讀回其餘四場共有的識別碼，`<first prefix>` 是第一場 `/RID=` 前面那段、和 `<shared id>` 不同時的那一段；第一場的識別碼沒有 `/RID=` 而和 `<shared id>` 不同時寫 `<first id>`；其餘四場沒有共有的識別碼時，記下它們不共有一個，第一場不做比對，有 `/RID=` 時寫 `<first prefix>/RID=…`（`<first prefix>` 就是它 `/RID=` 前面那段），沒有時寫 `<first id>`），`notes` 那一項只回報符合或不符合，不貼回應原文，也不貼 `list_events` 的列；`/RID=` 的數字與開始時間是要量的值，照實寫。擋不擋 tag 看做了的每一次重試的回應（至多四次），以及兩次都不符的讀回，依序對照，第一個符合的就是；只有下面四類，不得依性質相似類推：（1）有寫入（包括建出新的系列）：回應的 `action` 是 `created`，或重試前後的 `list_events` 場次數不同，或有場次的標題、開始、結束或識別碼不同：擋 tag。只有其他欄位不同時，再讀一次：第二次讀到的與重試前相同，就是讀取的落差，記下是哪一欄，回報到 #591，照下面的類別繼續對照；仍然不同，就當成有寫入：擋 tag。（2）擋 tag，只有下面三種：第 11 列回 `skipped`：回報到 #591 與 #544。第三場還在，`skipped` 卻告訴呼叫者第三週已經排除，和第 13 列的 `skipped` 一樣是錯的回應。第 10 列回 `skipped` 而 `id` 不是系列的識別碼，或讀回裡沒有系列的識別碼（其餘四場沒有共有的識別碼）時第 10 列回 `skipped`，不論 `id` 是什麼：回報到 #544 與 #591。`skipped` 是成功的回答，告訴呼叫者事情已經做完；它的 `id` 不是讀回其餘四場共有的那個識別碼時，呼叫者可能接著對機械比對不接受為 `<shared id>` 的識別碼做事（`<first prefix>` 也是：讀回看得到它，但它不是 `<shared id>`），或沒有東西可做（`id` 是 `unknown` 時）。這個比對是機械的，只看是不是同一個識別碼：`unknown` 不是；第一場識別碼 `/RID=` 前面那段和共有的識別碼不同、而 `id` 是那一段時也不是，不另外判斷那一段算不算這個系列。讀回裡沒有共有的識別碼時，讀回無法確認 `skipped` 指名的是這個系列，所以不論 `id` 是什麼都擋 tag。擋 tag 的是沒有指名、或無法確認指名讀回這個系列的成功回答，不論它是怎麼來的；和第 13 列一樣，錯的 `skipped` 擋 tag。形狀 D 照設定是 CHANGELOG #544 說的那種比對：比對到的是系列被原地修改的第一場；#544 以那個系列檢查、回 `skipped` 時，`id` 是比對到的事件 `/RID=` 前面那段（它檢查的那個系列）：照設定的形狀（讀回的第一場是 `<shared id>/RID=…`）是 `<shared id>`，讀回的第一場是 `<first prefix>/RID=…` 時是 `<first prefix>`。照設定的形狀下，別的 `id` 不是 #544 對讀回看到的形狀給的回答，可能來自重試讀到的事件和讀回看到的不一樣；讀到的不一樣本身不是擋 tag 的理由：第四類的回應也可能這樣來，不擋 tag。讀回的第一場是 `<first prefix>/RID=…` 時，`id` 是 `<first prefix>` 的 `skipped` 可能正是 #544 對讀回看到的形狀給的回答；它不是 `<shared id>`，照上面的機械比對仍擋 tag。照 `ExclusionRetryTarget.resolve` 與 `createEvent` 的程式，別的 `id` 例如可以這樣出現：比對到的事件讀得出自己的重複規則、識別碼不帶 `/RID=`、也不是 detached 時，以它自己的識別碼檢查並回答，那個識別碼不是讀回其餘四場共有的那個識別碼時就是別的 `id`；比對到的事件是 `Y/RID=…`，而 `Y` 讀得出重複規則與請求的標題、第一個時段是請求的開始時間、比對到的是它原地修改的第一場時，以 `Y` 檢查，回 `skipped` 時 `id` 是 `Y`，`Y` 不是那個共有的識別碼時也是別的 `id`；比對到的事件沒有識別碼時，排除日的檢查整段略過，`id` 回 `unknown`。比對到的事件是第一場自己的 `<prefix>/RID=…` 時，`skipped` 的 `id` 是 `/RID=` 前面那段 `<prefix>`，所以那個場次自己的識別碼不會是 `id`。同一個時區的讀回兩次都不符：記下兩次各是哪一項不符，回報到 #591，那個時區沒有量到，由維護者決定怎麼量。（3）第 10 列回 `skipped`、`id` 是系列的識別碼，或第 11 列回衝突、指名系列的識別碼與第三場的日期：預期的結果。讀回裡沒有共有的識別碼時，沒有系列的識別碼可比，這兩種回應都不在這一類（第 10 列的 `skipped` 已在第二類）。（4）其餘的回應（`created` 已在第一類）：記下來，回報到 #591，不擋 tag。它們是「沒有檢查」的錯誤、#534 那句、指名別的識別碼或日期的衝突、讀回裡沒有共有的識別碼時第 11 列指名識別碼的衝突（沒有系列的識別碼可比）、第 10 列的衝突與其他錯誤（有寫入的已在第一類，`skipped` 都在第二、三類），都是不寫入的錯誤，最多讓那個時區的重試多回一次錯誤（PR #582 之前的 `main` 在這個形狀也回衝突：在 +08:00 量過（PR #582 的裝置表，第 10、11 列都回衝突），UTC 與 America/Los_Angeles 照 `65722b27` 的程式推得，比對到的第一場沒有自己的規則）。

第 1 到 5 列在 2026-11-23 用這個 PR 的第一版與 `main`（`65722b27`）、2026-11-24 用 verify 第一、二輪修正後的版本與 `main` 做過；第 6、7 列在 2026-11-24 用第一輪修正後的版本、第一版與 `main` 做過；
第 8 到 12 列在 2026-11-24 用第二輪修正後的版本、第一輪修正後的版本與 `main` 做過。都是 iCloud、Developer ID 簽章的 release build，結果記在 #544 與 PR #582。
第 13、14 列是 PR #582 verify 第三輪留下的兩項（#591），還沒做過，結果記在 #544 與 #591。
沒量過：系列物件讀不出規則或讀出另一個標題的第一場、回報自己有規則的 detached 場次、被來源回報成 detached 的一次性事件（它會拿到「沒有檢查」的錯誤，那句話講的是被單獨修改過的場次，套在它身上不對；兩邊都拒絕、都不寫入）、
iCloud 以外的來源、長駐 process（session MCP）上讀到過期的系列物件。結束後依 id 刪掉日曆，隔一分鐘以上用名稱過濾的列表數兩次，名稱含 `#544` 的都是 0。

## Release gate：重複系列的重試與被單獨修改過的第一個場次（#578）

#578 的兩個決定（`CreateRetryIdentity.answeredSeries`、`retitledFirstOccurrence`）是純函式，都建立在 #544 的 `ExclusionRetryTarget.resolve` 上，`createEvent` 的接線由 `CreateRetryIdentityWiringTests` 釘住。
重試什麼都不寫，是 stateless 的，所以用 `--cli` 做（見上表），不用 AppleScript、不用 session MCP，只在名稱含 `#578` 的拋棄式日曆上做，每種形狀一個日曆。
**不要用 `create_events_batch` 做裝置格**：batch 的路徑在 #590 之前會讀其他行事曆（`similar_events` 的搜尋），舊版 binary 都是這樣。batch 由 handler 測試與 wiring pin 涵蓋。
**每一列的 setup 與第 5 列 X 在 #573 之前會讀其他行事曆**：`update_event` 帶 `occurrence_date`（每個形狀改第一場或某一場都用它），以及第 5 列 X 的帶排除日的 `create_event` 與重試，經 `findOccurrence`／`dayReadings` 查當天。PR #589（#573）已合併，這兩個查詢現在只讀系列物件的日曆（`OccurrenceLookup`），所以用含 #589 的 binary 時，第 1 到 6 列都只讀拋棄式日曆，可以在裝置上跑；含 #589 之前的 binary（例如 `main` 的 `88e5158a`）會讀當天所有行事曆，**不要**拿它在裝置上對照。#573 的前提（來源回報的場次在系列的日曆裡）沒有在裝置上量過，只有 iCloud 上 #426 的結果間接支持，見下一節。

**出 #578 的版本打 tag 之前**，用出版的 binary 重做下面全部的列（第 1 到 6 列）。第 5 列不再拿 #578 之前的 binary 對照：那些 binary 都在 #589 之前，會讀其他行事曆；它們的結果已在 2026-11-24 記在 #578。每一列都是同標題、同開始時間的 `create_event`，前後各 `list_events` 一次（只列那個拋棄式日曆，範圍的取法同 #544 一節的第 1 到 13 列）。

形狀 N：每週一次、共六場、時區 Asia/Taipei 的系列，用 span `this` 只改第一場的 `notes`。

1. 重複規則、不帶排除日：`skipped`，`id` 是系列的識別碼（`main` 是第一場的識別碼）。
2. 同上，`excluded_occurrence_dates: []`：同第 1 列。
3. 一次性事件（不帶 `recurrence`）：`skipped`，`id` 是第一場的識別碼（與 `main` 相同）。

形狀 D：同形狀 N 但為全天系列。

4. 重複規則、不帶排除日：`skipped`，`id` 是系列的識別碼。

形狀 T、X：同形狀 N 的系列，用 span `this` 把第一場的標題改掉。

5. 重複規則、原標題、不帶排除日（T）與帶排除日（X）：失敗，訊息說無法判斷是不是那個系列的重試，什麼都沒建（#578 之前的 `main` 建出第二個系列，2026-11-24 量過）。

形狀 M、R、F、L（#544 gate 的第 6 到 9 列的系列，不帶排除日）：

6. 四種都回 `skipped`，`id` 是比對到的場次的識別碼，與 `main` 相同。

2026-11-24 在 iCloud 用這個 PR 的 Developer ID 簽章 release build 與 `main`（`88e5158a`）做過，結果記在 #578 與它的 PR。沒量過：長駐 process 上讀到過期的系列物件、iCloud 以外的來源。
結束後依 id 刪掉日曆，隔一分鐘以上用名稱過濾的列表數兩次，名稱含 `#578` 的都是 0。

## Release gate：第一個場次被單獨移走之後的重複系列重試（#585）

**沒有在裝置上量過。** #585 的決定（`CreateRetryIdentity.secondSlot`、`movedFirstOccurrence`）是純函式，`createEvent` 的接線由
`CreateRetryMovedFirstOccurrenceWiringTests` 釘住。它依賴兩件裝置上的事，都沒有量：系列物件（不 refresh）的 `startDate` 顯示移走後的時間、
`isDetached` 是 false；#503 的第一時段證明（`wholeSeriesBaseline`）在移走的形狀上把系列的第一個時段讀成原本的時段（列在物件開始時間的
那一個場次帶 `/RID=`）。任一件不成立，證明就不成立，重試照 `main` 建出第二個系列（不比 `main` 差，但這個修正在該來源上不會觸發）。
重試什麼都不寫，是 stateless 的，用含 #589 的 binary 的 `--cli` 做，不用 AppleScript、不用 session MCP、不用 `create_events_batch`
（理由同 #578 一節），只在名稱含 `#585` 的拋棄式日曆上做，每種形狀一個日曆。

**出 #585 的版本打 tag 之前**，用出版的 binary 做下面全部的列。每一列先用 `--cli` 建每週一次、共六場、每場一小時、時區 Asia/Taipei、還沒開始的系列，
再用 `update_event` span `this` 帶 `occurrence_date` 改第一場，然後送同標題、同開始時間、同規則的 `create_event`，前後各 `list_events`
一次（只列那個拋棄式日曆）。

1. **往後移**：第一場移到同一天晚一小時（往後移超過 30 秒，移走的那一場就不再與請求時間前後 30 秒的窗口重疊，與每場多長無關）：失敗，訊息說第一個場次被單獨移走、無法判斷是不是那個系列的重試，什麼都沒建（`main` 建出第二個系列）。
2. **往前移**：第一場移到前一天：預期同第 1 列。往前移時，移動距離要大於每場的長度加 30 秒，移走的那一場才不會與窗口重疊；否則標題查詢會直接比對到它、回 `skipped`（每場一小時、移到前一天，遠大於這個距離）。若建出第二個系列，記下系列物件的 `occurrenceDate`：讀成移走後的時間時，證明以 `ridAfterStart`
   不成立，是已知限制（CHANGELOG 的 Not covered），記在 #585，不算失敗。
3. **移走並改標題**：第一場晚一小時並改標題：同第 1 列（系列物件讀的是系列自己的標題）。
4. **刪除**：用 span `this` 刪第一場：建出第二個系列（不在範圍內，與 `main` 相同）。
5. **全天移到別天**：全天系列，第一場移到隔天：同第 1 列。
6. **對照組**：第一場不動：`skipped`，`id` 是系列的識別碼（與 `main` 相同，#578 之前也是）。

第 1、3、5 列若建出第二個系列，就是上面兩件裝置上的事有一件不成立：記下系列物件的 `startDate`、`occurrenceDate`、`isDetached`（`list_events`
讀得到的部分）與列在移走時間的場次的 id 形狀（不貼真實 id，寫 `<series id>/RID=…`），回報到 #585。結束後依 id 刪掉日曆，隔一分鐘以上
用名稱過濾的列表數兩次，名稱含 `#585` 的都是 0。
沒量過、這些列也量不到的：長駐 process（session MCP）上系列物件不 refresh，別處改過的標題可能還是舊值，因而以舊標題誤拒或漏掉（#578 一節列過同類情形）；
另一種規則的同標題系列在請求的第二個時段有場次、證明成立時也會被拒絕（規則不比對，與 #578 相同），這是設計，不是失敗。

## Release gate：場次查詢只讀系列的日曆（#573）

#573 讓 `findOccurrence` 與 `dayReadings` 只查系列物件的日曆（`OccurrenceLookup`），證據是記錄每次查詢點名哪些日曆的假 store，以及每個呼叫端傳哪個物件的日曆的原始碼釘選；沒有在裝置上跑過。改動之前的 binary 會列出每個日曆的那一天，所以**不要**拿 `main` 的 binary 在裝置上做對照。

依賴而沒量過的前提：來源回報一個場次時，它的日曆就是系列的日曆。iCloud 上把新日曆給一個場次會搬走整個系列（#426，量過）；Google、Exchange 沒有量過。前提不成立時，查不到的場次在 `update_event`、`delete_event`、`delete_events_batch`、`move_events_batch` 回拒絕或該列失敗，什麼都沒寫；但相同的 exclusion retry 會把那天當成已排除而回 `skipped`，`main` 則回 conflict（#182、#534 防的就是這種假 `skipped`）。

**不擋 tag**；有 Google 或 Exchange 帳號時，在該來源名稱含 `#573` 的拋棄式日曆上，用剛 build 的 binary 的 `--cli`。系列一律用 `create_event` 建（不要用 `create_events_batch`：在 #590 之前的 binary 上，它的 `similar_events` 會讀每個日曆）；每次讀回都用 `list_events` 帶 `calendar_name` 只列這個拋棄式日曆：

1. `create_event` 建每週 3 次的系列 → `delete_event` 用系列 id、span `this`、`occurrence_date` 為第二場：要成功；`list_events`（`calendar_name`）讀回只剩第一、三場。
2. `create_event` 另建一個系列 → `update_event` 用系列 id、span `this`、`occurrence_date` 為第二場、只改 `title`：要成功；`list_events`（`calendar_name`）讀回只有第二場的標題變了。
3. `create_event` 帶 `recurrence.excluded_occurrence_dates`（第二場）建系列 → 用同樣的參數再呼叫一次：要回 `skipped`；再用排除日為第三場的參數呼叫：要回 conflict。回 `skipped` 就是該來源把第三場回報在別的日曆。

任一步回「not found」或「No occurrence of this event falls on occurrence_date」，或第 3 步第三次呼叫（排除日為第三場）回 `skipped`，就是該來源把場次回報在別的日曆，回報到 #573（第二次呼叫參數相同，回 `skipped` 是預期的）。第 3 步的第一次呼叫也可能整個失敗，回「excluded_occurrence_dates: no occurrence exists on <日期>. The new series was rolled back」：系列先存下、找不到排除日的場次之後又被刪掉，讀回沒有事件；這也是同一個原因，同樣回報。結束後依 id 刪掉日曆；隔一分鐘以上數兩次殘留，每次都是 `list_calendars` 的結果在本機依名稱過濾後只留下數目（`list_calendars` 本身列出所有日曆的名稱，不留存），名稱含 `#573` 的都是 0。

## Release gate：全天系列的 create-undo 與單獨改回的場次（#563）

#563 讓 create-undo 的 `modified_occurrences` 檢查（`UndoPostState.onItsSlot`）在主機時區於場次那一天的 00:00 UTC 位於 UTC 或其以東時（隨季節跨過 UTC 的時區只在那個季節），把全天系列中單獨改過、
又改回系列值的場次當成仍在原時段：`/RID=` 剛好是 00:00 UTC、這個時刻在主機時區也是同一天、場次開始於那天的第一個時刻。只有純函式
測試（`AllDayOccurrenceSlotTests`，含對 instant 比較的 33 個時區格點）與原始碼釘選；裝置上沒有量過。要在 session MCP 上做，是因為
create-undo 有狀態（undo stack 在長駐 process 裡），`--cli` 走不到。下面第 1 到 3 步（第 3 步重做第 1 步）用系列 ID、span `this` 加 `occurrence_date` 的
`update_event`，不論在 session MCP 還是 `--cli`，都經過 `findOccurrence`，它的查找會跨日曆列舉、讀到真實行事曆（#573，PR #589）。
所以：**等 #573 合併後才做**；只由維護者本人在重啟後的 session MCP 上做（行為探測確認是新 binary 之後），任何 lane 或 agent 都不做；
只用名稱含 `#563` 的拋棄式日曆，主機時區照實記下：

1. session：`create_event` 建全天、每週、5 次的系列 → session：`update_event` 用系列 ID、span `this`、`occurrence_date` 為第 3 場，改
   `notes` → 同樣再把 `notes` 改回空的（場次仍是 detached，欄位等於系列）→ `undo` 兩次（兩筆 update-undo：拒絕並丟棄，或照訊息處理）→
   最後一筆 create-undo：主機時區在第 3 場那一天的 00:00 UTC 位於 UTC 或其以東時要刪掉整個系列；記下回應。
2. 同上，但第 3 場用 `update_event` 帶 `start_time` 移到隔天（全天）→ create-undo 要以 `modified_occurrences` 拒絕，什麼都沒寫。
3. 主機時區在第 3 場那一天的 00:00 UTC 位於 UTC 以西時（`TZ` 只改 server process，系統時區沒有量過），第 1 步預期仍以 `modified_occurrences` 拒絕；記下結果。

任何一步與預期不同就回報到 #563。結果記在 #563。結束後刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#563` 的都是 0。

## Release gate：只寫日期的 recurrence.end_date 包含當天（#584）

#584 讓 `recurrence.end_date` 只寫日期時，存成那天在讀取時區的最後一秒（下一天的第一個時刻減一秒）。純函式與 handler 測試涵蓋五個寫入路徑；
2026-11-25 已在 iCloud 用這個 PR 的 Developer ID 簽章 release build 與 `main`（`37f94bd6`）以 `--cli` 量過（結果見 PR 與 CHANGELOG）。
**出 #584 的版本打 tag 之前**，用出版的 binary（含 #589、#592）的 `--cli`，只在名稱含 `#584` 的拋棄式日曆與提醒事項清單上，
讀回一律帶 `calendar_name`（`list_events`、`list_reminders`）只讀那個日曆或清單：

1. `create_event` 每週一 10:00（`timezone` Asia/Taipei）、`end_date` 為第三個週一的日期：`list_events` 讀回三個場次，含最後那天。
2. `update_event` 用系列 ID、span `all`、`recurrence` 的 `end_date` 為第四個週一的日期：讀回四個場次。
3. `create_reminder` 帶時間的到期日、每週、`end_date` 只寫日期：`reminder_recurrence_rules[0].end_date` 是那天 23:59:59（主機時區）。
4. 對照：`end_date` 帶時間（那天 00:00）：存成給的時刻，事件只剩兩個場次。
5. 第 1 輪的修正（不帶 `timezone` 時用事件存著的時區）：`create_event` 帶 `timezone` America/New_York、每週一 21:00 的系列（臺北已是隔天週二）
   → `update_event` 用系列 ID、span `all`、`recurrence` 的 `end_date` 只寫日期（第三個週一）、**不帶** `timezone` → `list_events`（`calendar_name`）讀回：
   第三個週一（紐約）那一場還在，隔天沒有多出一場。主機在 UTC 以東時，再用 Asia/Tokyo 之類比主機更東的時區做一次，同樣要保留最後一天、不多一場。
   這一步要用 #584 第 1 輪之後的出版 binary（含 37f94bd6 之後的 #589、#592），只在名稱含 `#584` 的拋棄式日曆上做。

結束後依 id 刪掉日曆與清單，隔一分鐘以上數兩次：`list_calendars` 的結果在本機依名稱過濾，只留下數目，名稱含 `#584` 的都是 0。

## Release gate：`--setup` 視窗的設定頁按鈕與開頭兩行（#621、#622）

#622 讓每一列在 denied、write-only 或 error 時各有一個「Open System Settings」，打開那一列自己的設定頁；互動路徑開頭印的兩行改成說會開設定視窗。只有純值（`SetupEntityState.offersSettingsPane`、`SetupSettingsPane.urlString(for:)`、`SetupRunner.openingLines(nonInteractive:)`）的單元測試與原始碼 pin：測試不能開視窗（會在跑 suite 的機器上搶焦點），也不能呼叫 `openSettings`（會打開系統設定）。Reminders 那一頁的連結（`Privacy_Reminders`）在 #622 之前從來沒有被呼叫過。#621 拿掉的 fallback 從來沒有編譯過，macOS 的 binary 不變，這裡沒有它的步驟。

**出 #622 的那個版本打 tag 之前，由使用者在場**，用剛 build 的 binary 從 Terminal 跑 `--setup`（代理不要跑，也不要按視窗裡的任何按鈕；不要為了這一步撤銷或重設真實的權限）：

1. Terminal 印的前兩行是 `CheICalMCP Setup — opening the setup window...` 與 `(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: <說明文件第 4 節的網址>. Close the window to finish.)`（#671），沒有非互動路徑的那兩行（`CheICalMCP Setup — non-interactive session: …`）。
2. 視窗開著、什麼都還沒按時，不出現 macOS 的權限對話框。
3. 剛好有一列是 denied、write-only 或 error 時（不要為了這一步去改權限）：那一列有「Open System Settings」，按下去打開的是那一列的設定頁（Reminders 那一列開「提醒事項」，Calendar 那一列開「行事曆」）；granted 的那一列沒有這個按鈕。兩列都是 granted 時，記成沒有驗到。
4. 兩列都 granted 時視窗顯示 `Both granted — Calendar & Reminders ready.`，關掉視窗後 `--setup` 結束、回到 shell。
5. 版面：視窗固定 480×460、不能縮放。有一列顯示 Grant 與「Open System Settings」兩個按鈕時（例如那一列是 denied），記下兩個按鈕、狀態文字與底部的 binary 路徑是否完整可見，沒有被裁切；`.mcpb` 安裝的路徑較長，有的話也看一次。有裁切就回報到 #622，不算這一步通過。
6. 非互動路徑（#625）：由使用者自己從另一台機器用 SSH 連進這台 Mac，跑同一個 binary 的 `--setup`（不要為了這一步改權限）。照 `main.swift` 與 `SelfDisclaim` 讀出的順序：stderr 可能先有 `[che-ical-mcp]` 開頭的行（`--setup: re-executing …`；re-exec 失敗時再加一行 `could not re-exec …`），有或沒有都記錄，不算失敗。stdout 依序是：判為非互動時的 `WARNING: --setup appears to be running in a non-interactive session.` 與 `Permission dialogs cannot appear here.` 兩行與一個空行；開頭兩行；一行 `Authorization target: …` 或 `WARNING: macOS will record this grant for …`（這一行是哪一種，有或沒有 `WARNING:` 都記錄，不算失敗）；空行；每一項一行狀態；有沒授權的項目時，一個空行、`Not granted:`、每一項一行（只寫狀態）與一行 `What to do: <說明文件第 4 節的網址>`（#671）；最後以 0（都已授權）或 1 結束。SSH 會不會被判為非互動沒有量過：印出的是互動路徑的 `CheICalMCP Setup — opening the setup window...` 時，記下來，這一步不判定。判定只看兩件事：開頭兩行與下面兩行逐字相同；不出現對話框、不開視窗。不送出請求這一步看不到（沒有對話框不代表沒有送出請求），由單元測試 `testEvaluateEntity_nonInteractive_neverRequests_forAnyStatus` 與 `requestBoth` 只有一個呼叫且傳 `true` 的原始碼 pin 保證。結果記在 #625；沒有 SSH 的環境就記成沒有驗到（開頭兩行與每一項的說明有單元測試，`main.swift` 與 `requestBoth` 有原始碼 pin）。

   ```
   CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.
   (No permission dialog can appear here. What to do: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)
   ```

7. 視窗上的文字（#671）：標題下面有一句說這一次的授權記在誰名下，要和 Terminal 那一行一致：Terminal 是 `Authorization target: CheICalMCP (…)` 時，視窗寫 `A grant made in this window is recorded for CheICalMCP (the Authorization target line this run printed before the window opened).`；Terminal 是 `WARNING: macOS will record this grant for …` 時，視窗寫 `A grant made in this window is NOT recorded for CheICalMCP: …`；Terminal 是 `Authorization target: unknown (…)` 時，視窗寫 `This run could not find which process a grant made here is recorded for: …`。每一列的狀態文字只寫狀態（`full access granted`、`write-only (partial)`、`denied or restricted`、`not yet determined`），不寫要按哪個按鈕；路徑前的標籤是 `This binary:`。兩邊對不上就回報到 #671，不算這一步通過。

結果記在 #622（第 7 步記在 #671）；第 3 步沒驗到，就在 release note 照 CHANGELOG 的寫法說明。

## Release gate：有時間的場次單獨改成全天（#564）

#564 在 `updateEvent` 拒絕「span `this`（經系列 ID 加 `occurrence_date`，或經場次自己的 ID）對有時間的場次寫 `all_day: true`」，在寫入任何欄位之前，什麼都不寫。拒絕只有純函式與原始碼釘選的測試（`TimedOccurrenceAllDayTests`、`TimedOccurrenceAllDayWiringTests`）；寫入本身沒有改，所以原因（場次自己的時區、場次而非一次性事件、主機在 UTC 以東）也還沒分開。lane 的 session 沒有日曆授權（簽章的 binary 回 `Calendar access denied`），下列各格都沒有做過。

**拒絕（不擋 tag）**：用剛 build 的 binary 的 `--cli`，只在名稱含 `#564` 的拋棄式日曆上做，`list_events` 一律帶該日曆名：

1. 計時每週 ×3 的系列（2026-12-21 起 07:00–08:00、`timezone` Asia/Taipei）→ `update_event` 系列 ID、span `this`、`occurrence_date` 2026-12-28、`all_day: true`、`start_time`／`end_time` 2026-12-30：回 #564 的拒絕，讀回三場都還是 07:00–08:00、沒有全天場次。
2. 同一個系列、同一個呼叫不帶日期（只有 `all_day: true`）：同樣拒絕。
3. 對照：全天每週 ×3 的系列，同樣的呼叫要 `updated`，讀回那一場是 2026-12-30 一天（#543 第 1 步的 setup）。
4. 對照：一次性計時事件（不帶 `timezone`）`all_day: true`、`start_time`／`end_time` 2026-12-30：`updated`，讀回一天（#364 T1/T2）。

**分開原因（要修寫入時才需要，用 `37f94bd6`（#573，場次查詢只讀系列的日曆）之後、#564 之前的 binary，或拿掉拒絕的本機 build；只在拋棄式日曆）**：主機時區 Asia/Taipei，每格讀回主機時區與 `TZ=America/Los_Angeles` 各一次，記下 `start_date`、`end_date`、`*_local` 與 `item_timezone`：

| 格 | 系列或事件 | 呼叫 | 分開什麼 |
|---|---|---|---|
| C1 | 計時每週 ×3、`timezone` Asia/Taipei | 上面第 1 步 | 基準 |
| C2 | 一次性計時 2026-12-28 07:00–08:00、`timezone` Asia/Taipei | `all_day: true`、2026-12-30 | 場次或時區 |
| C3 | 一次性計時、不帶 `timezone`（先讀回 `item_timezone`） | 同上 | 對照（#364 T1/T2） |
| C4 | 計時系列、不帶 `timezone`（先讀回 `item_timezone`） | 同 C1 | 場次上的時區 |
| C5 | 計時系列、`timezone` Asia/Tokyo | 同 C1 | UTC 日（12-29–12-30）、主機日（12-30）、事件時區日（12-30–12-31） |
| C6 | 同 C1 | 同 C1，加 `clear_timezone: true` | 拿掉時區有沒有用 |
| C7 | 同 C1 | 同 C1，呼叫時 `TZ=America/Los_Angeles`（setup 在主機時區） | 只移動 process 時區，不等於系統時區在 UTC 以西的 Mac |

結果記在 #564。結束後刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#564` 的都是 0。系統時區在 UTC 以西的 Mac、iCloud 以外的來源都沒有量過。

## Release gate：`/RID=` 兩種讀法可能不一致時拒絕（#557、#569）

#557、#569 讓四個讀 `/RID=` 的檢查在兩種讀法（時刻，以及牆上時間）可能不一致時拒絕：create-undo 的 `modified_occurrences` 檢查（`UndoPostState.keepsSeriesTimeOfDay`）、
經場次自己識別碼的 `days_of_week` / `days_of_month` 檢查（`DetachedOccurrenceSpan.originalDays`）、#509 的規則結束檢查（`RuleEndShift.Listed.wallSlot`），
以及經場次自己識別碼的 `occurrence_date`（`OccurrenceDateMatch.answer`）。只有純函式測試（`RIDTwoReadingsTests`，四個讀者各有對照 `main` 的格點）與原始碼釘選
（`RIDTwoReadingsWiringTests`）；裝置上沒有量過（實作的 session 沒有行事曆權限）。後三者只在場次讀回來**自己沒有時區**時採用第二種讀法；
系列沒有時區時單獨修改的場次讀回來有沒有時區，是從程式讀出的（span `this` 不指定時區），沒有量過。這一步不擋 tag，結果記在 #557、#569。
只用名稱含 `#557` 的拋棄式日曆，主機時區照實記下（要不在 UTC offset 0）。系列的建立、`clear_timezone` 與場次的單獨修改都用 `--cli`：

1. **場次的時區**（`--cli`）：建每週 ×5、有 `end_date`、第一場在下週的計時系列 → `update_event` 系列 ID、span `all`、`clear_timezone: true` →
   `update_event` 系列 ID、span `this`、第 3 場的 `occurrence_date`，只改 `title` → 只列這個拋棄式日曆的 `list_events` 讀回第 3 場：記下 `item_timezone`
   與 id 的 `/RID=` 數字。`item_timezone` 不是 null，就是讀者 2 到 4 在這個來源上不會採用第二種讀法，回報到 #557。
2. **#569 的例子**（`--cli`）：第 1 步的第 3 場用它自己的 id、span `this` 把開始時間移到兩天後 → 用它自己的 id、span `this`，`occurrence_date` 分別為原日、
   原日前一天（主機在 UTC 以東；以西則為後一天）、顯示的開始日，只改 `notes`：顯示的開始日要成功；兩種讀法的日子不同時，原日與另一天都要以
   「The recurrence ID does not establish its original day here」拒絕，什麼都沒寫。
3. **create-undo**（重啟後的 session MCP，行為探測確認是新 binary 之後；只由維護者本人做）：這個形狀要系列有了與 create 紀錄相同的時區、
   而場次的數字是牆上時間，本機做不出來（`clear_timezone` 之後 #236 的 `timezone` 比對會先拒絕）。可做的對照：session 上 `create_event` 建每週 ×5 的
   計時系列 → `--cli` 把第 3 場的標題改掉再改回 → session `undo`（create-undo）：數字是時刻、場次在系列的時刻上，要刪掉整個系列，和這次改動之前一樣；
   以 `modified_occurrences` 拒絕就是時刻的比對在這個來源上不成立，回報到 #557。

任何一步與預期不同就回報。結束後刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#557` 的都是 0。

## Release gate：第一個時刻在午夜後幾秒的那一天（#572）

#572 把 `AllDayRange.storedDays` 辨識 iCloud 形狀的午夜缺口下限由 60 秒改成 1 秒。秒級缺口只出現在 1946 年以前的地方平時（本機 2026f 時區資料掃到 13 天，4 到 56 秒，例如 America/Whitehorse 1900-08-20 從 23:59:59 跳到 00:00:12）。這一天全天事件的儲存形狀（從 00:00:12 起、到下一天 00:00:11）是由 #546 量過的一小時形狀推得，只有純函式測試（`AllDayStoredDaysTests`）；lane 的 session 沒有日曆授權，下列各格都沒有做過，**不擋 tag**。

用 `--cli`，server 程序一律設 `TZ=America/Whitehorse`，只在名稱含 `#572` 的拋棄式日曆上做，`list_events` 一律帶該日曆名。EventKit 回的原始起訖只有不校正秒級缺口的 binary 看得到，所以每一格讀兩次：一次用 #572 之前的 `main`（例如 `af499214`，只用帶日曆名的 `list_events`），一次用剛 build 的 binary：

1. 用剛 build 的 binary `create_event` `all_day: true`、`start_time` 與 `end_time` 都是 `1900-08-20`。舊 binary 讀到的是原始起訖：預期 `1900-08-20T09:00:12Z` 到 `1900-08-21T09:00:11Z`。新 binary 讀到的預期是 `1900-08-20T09:00:12Z` 到 `1900-08-21T08:59:59Z`。
2. 同樣建 `1900-08-19` 與 `1900-08-21` 各一天：兩個 binary 讀到的相同。
3. 舊 binary 讀到的原始起訖不是「00:00:12 到下一天 00:00:11」時，記在 #572：那是另一種形狀，新 binary 照原樣顯示，校正沒有作用。
4. iCloud 收不下 1900 年的事件（建立失敗或日期被改）時，記下回應，這一格記成無法在裝置上量。

結果記在 #572。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#572` 的都是 0。

## Release gate：沒有時區的系列經修改場次的 id 做 span `future` 刪除被拒絕（#549）

（span `future` 的更新見下一節 #550。）

#549 的拒絕（`DetachedOccurrenceSpan.floatingFollowingDeleteRefusal`）只有純函式測試，接到 `delete_event`、#428 與 #436 那三處只用
原始碼釘住，沒有在 `EKEvent` 上跑過。拒絕在讀紀錄與刪除之前，不寫入、也不進 undo，是 stateless 的：用剛 build、Developer ID 簽章的
release binary 的 `--cli`，只在名稱含 `#549` 的拋棄式日曆上做，在被修改的場次 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（例如 `+08:00`；第 1 到 3 步與第 6 步是第 3 場，第 4 步的第一個系列是第 1 場，第二個系列是第 2 場，也就是第 1 場刪掉後留下的最早一場）。`update_event`、`delete_event`
帶 `occurrence_date` 只讀系列所在的日曆（37f94bd6 之後）；`list_events` 一律只列這個日曆。**這一節還沒有在裝置上跑過，不擋 tag**。

1. 照第 8 格（F）的做法建沒有時區的每週系列（6 場、還沒開始、有 `end_date`），讀回 `item_timezone` 是 null；span `this` 原地改第 3 場的
   標題，讀回它的 id（`/RID=` 是牆上時間讀成 UTC，#539）。
2. `delete_event` 經那個 id、span `future`：拒絕，訊息含 `(#549, measured on iCloud for an occurrence edited in place and for one moved later)`
   與 `Nothing was deleted.`；另一次 `--cli` 的 `list_events` 6 場不變（含第 3 場）。
3. 照訊息：`delete_event` 經那個 id、span `this` 刪第 3 場：只有第 3 場不在，其他 5 場不變。訊息沒有給經系列 id 的路，整串或從某一場起的部分
   交給行事曆 App（PR #648 verify r3）。
4. 另一個同樣的系列，span `this` 原地改**第 1 場**的標題 → `delete_event` 用系列 id、span `all`（#428 經第一場的那條路）：拒絕，訊息以
   `This series' first occurrence was edited on its own` 開頭、以 `Nothing was deleted.` 結尾，6 場不變。`delete_events_batch` 的 `event_ids`
   只放系列 id、span `all`，先 `dry_run: true`、再 `false`：兩次那一列都是同一則拒絕，結尾是 `This row deleted nothing.`，什麼都沒刪。訊息提
   `delete_event` 的 span `this` 與行事曆 App，不提經系列 id 的 span `all`（PR #648 verify r2：每一場都被單獨修改過時，那條路會再碰到同一個拒絕）。
   另一個同樣的系列，span `this` 刪掉第 1 場、再原地改第 2 場的標題 → 同樣用系列 id、span `all`：拒絕，訊息以
   `This series' first occurrence was deleted and the earliest one left was edited on its own` 開頭，什麼都沒刪。
5. 對照（第 8 格以外）：有時區（Asia/Taipei）的同樣系列，原地改第 3 場，經它的 id 帶 span `future` 刪除：照常刪除，第 3 場起都不在
   （#549 表格第 4 列的形狀）。
6. 往前移的形狀（PR #648 verify）：另一個同樣的系列，把第 3 場移到第 2 場的前一天 → 經它的 id、span `future` 刪除：拒絕，與第 2 步同一則
   訊息，6 場都在。

這台 Mac 在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差為 0（不在夏令時間切換時）時，兩種讀法相同，第 2 步不會被拒絕；若在那裡跑，記下剩下哪些場次（#549 在時差 0 沒有量過）。結果記在 #549。結束後
依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#549` 的都是 0。

## Release gate：浮動系列的修改場次讓 #503 拒絕時寫明原因（#553）

#553 只改拒絕訊息的原因，哪些呼叫被拒絕沒有改變（`DeletedOccurrenceVerdictEquivalenceTests` 的 4,000 組產生輸入）。純判定有單元測試，
哪些場次算「兩種讀法」（`deletedOccurrenceVerdict` 裡的條件）只用原始碼釘住，沒有在 `EKEvent` 上跑過。這一格**沒有跑過，不擋 tag**；
拒絕不寫入，是 stateless 的，用剛 build 的 binary 的 `--cli`，只在名稱含 `#553` 的拋棄式日曆上做，在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（例如 `+08:00`）：

1. 照 #532 那一節第 13 格（G）的做法建沒有時區、晚上 20:00、每週、還沒開始的系列（它引用第 8 格的做法），讀回 `item_timezone` 是 null；
2. span `this` 原地改第 3 場的標題，讀回它的 id（`/RID=` 是牆上時間讀成 UTC）；
3. `update_event` 用系列 id、span `all`，只帶 `timezone: "Asia/Taipei"`：要被拒絕，訊息含 `carries its original time either as an instant`
   與 `(#539, #553)`，不含 `a listed occurrence falls where the rule gives none`，什麼都沒寫（另一次 `--cli` 的 `list_events` 只列這個日曆，6 場不變）。

這台 Mac 在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差為 0（不在夏令時間切換時）時，同樣的寫入不會被這個檢查拒絕（#645），不要在那樣的 Mac 上做第 3 步。結果記在 #553。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上
`list_calendars` 兩次，名稱含 `#553` 的都是 0。

## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）

#550 的拒絕（`DetachedOccurrenceSpan.floatingFollowingUpdateRefusal`，條件與 #549 共用 `readsTwoWays`）只有純函式測試，接到
`updateEvent` 只用原始碼釘住，沒有在 `EKEvent` 上跑過。拒絕的時機看解析出的物件有沒有自己的重複規則，與 canonical spec 那條 requirement 的分法相同：
沒有自己的重複規則時，檢查的是那個物件本身，拒絕在用它建 undo 紀錄的 snapshot 之前；有自己的重複規則時，必須帶 `occurrence_date`，檢查的是它選出的場次，
拒絕在 snapshot 建好之後、指定任何欄位之前。兩條路都不寫入、也不進 undo。下面做 span `future` 呼叫的步驟都經場次自己的 id，是照第一條路設計的：
這個檢查會拒絕的是第 2、7 步與第 4 步讀回 null 的那一支；第 5 步是對照（場次有時區，不拒絕），第 4 步讀回系列時區的那一支也不拒絕；第 6 步是 span `all`，這個檢查的兩條路都走不到。
iCloud 上被單獨修改過的場次不回報自己的重複規則，所以經它自己的 id 走第一條路；這一節還沒有跑過，這也還沒有在這裡量到。第二條路在兩種情形會拒絕：`occurrence_date`
選到 store 回報為單獨修改過的場次，或呼叫者傳入的 id 本身帶 `/RID=`（場次自己的 id 解析成帶規則的物件）；兩種情形都還要那個場次是計時、本身沒有時區，而且它的識別碼或外部識別碼帶的 `/RID=` 數字讀成兩種時刻（經系列 id 時只有外部識別碼帶得到，因為查找選的是識別碼就是系列 id 的事件）。
經系列 id 加 `occurrence_date` 在 iCloud 上每次都走第二條路，系列 id 不帶 `/RID=`，查找也只選系列 id 底下的場次，不會選到單獨修改過的場次（#532），
所以不會拒絕；場次自己的 id 解析成帶規則的物件，在 iCloud 上沒有見過，Google 與 Exchange 沒有量過；沒有步驟涵蓋第二條路上的拒絕。這個拒絕是 stateless 的：用剛 build、
Developer ID 簽章的 release binary 的 `--cli`，只在名稱含 `#550` 的拋棄式日曆上做，在被修改的場次 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（第 1 到 3 步與第 7 步是第 3 場，第 4 步是第 13 格（G）原地修改的那一場）。`list_events` 一律只列這個日曆。
**這一節還沒有在裝置上跑過，不擋 tag**。

1. 照 #549 那一節第 1 步建沒有時區的系列並原地改第 3 場的標題，讀回它的 id。
2. `update_event` 經那個 id、span `future`、只帶 `title`：拒絕，訊息含 `(#550, measured on iCloud)` 與 `Nothing was written.`；另一次 `--cli`
   的 `list_events` 讀回 6 場，標題都不變。
3. 照訊息：`update_event` 經那個 id、span `this` 改標題：只有第 3 場的標題改了（訊息不給經系列 id 的路，PR #648 verify r3）。記下每一場的標題與開始（
   開始的那一天都不變）。
4. 第 13 格（G）的形狀（被修改之後才給系列時區）：**`56d8d8c9` 之前的簽章 build 只用來替系列設時區**（見第 13 格；它沒有這個檢查，
   不要用它做讀回或更新）。之後換回這次要測的 build：先讀回被修改場次的 `item_timezone`，記下它是 null 還是系列的時區。null 時，第 2 步的
   呼叫要被拒絕；是系列的時區時，這個修正不拒絕它，呼叫照常執行，記下之後的場次在哪一天（#550 的量測形狀，這個修正沒有涵蓋）。
5. 對照：有時區的同樣系列（場次在有時區時被修改），經它的 id 帶 span `future` 改標題：照常更新（第 10 格的形狀）。
6. span `all`（PR #648 verify，這次沒有改、也沒有量過）：另一個沒有時區的同樣系列，原地改**第 1 場**的標題 → `update_event` 經第 1 場自己的 id、
   span `all` 改標題，另一個同樣的系列改用系列 id、span `all`（#428 路線）：這兩個都不被這個檢查拒絕，做的是同一個從第一場起的 `.futureEvents`
   儲存。記下每一場的標題與開始在哪一天；之後的場次換了一天就回報到 #550。
7. 往前移的形狀：同 #549 那一節第 6 步，但改成 `update_event` 帶 span `future` 改標題：拒絕，與第 2 步同一則訊息，6 場的標題都不變。

結果記在 #550。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#550` 的都是 0。

## Release gate：搬移讓系列換了 identifier 之後，單一場次刪除的復原仍認得它（#537）

#537 讓會把 undo 紀錄改到新 identifier 的寫入（`move_events_batch` 的 in-place 搬移與它的 undo、`update_event` 對整個系列
改行事曆；`update_event` 的 undo 與 `keep_later_edits` 也呼叫，但只跑在一次性事件上，所以什麼都不記）把系列的改名記進
`SeriesRecreations`（`noteRename`，與重建的紀錄分開，所有系列合計最多 512 筆不同的改名，依第一次記下的順序淘汰；同一筆再記一次不會移到最後）。#321 的檢查先用 `main` 原本的名稱比對，再加上
改名得到的名稱（`aliases(of:)`，從原系列自己的 event identifier 出發、每一跳都只認 event identifier，只加經過至少一次改名才得到的名稱；
改名得到的 external identifier 只在記下它的那個行事曆、而且該系列在檢查當下仍在那裡、讀回的 UID 仍是那一個時才算）。這只有純函式、記憶體內 store 與原始碼釘選的測試；整串搬移在 Google 帳號內會不會讓系列換 identifier
沒有量過（#435 只量過一次性事件），這串步驟在任何 store 上都沒有跑過。undo 有狀態，`--cli` 走不到。這一節不擋 tag：
在有 Google 帳號、維護者在場時，於重啟後的 session MCP 上（行為探測確認是新 binary 之後）做。使用者在 Google 帳號手動建兩個
拋棄式日曆 GA、GB（`create_calendar` 只建在預設來源），名稱都含 `#537`。

**與 `main` 的比較**：`main` 以 event identifier 或 external identifier（UID）任一認得系列，而 UID 不經任何工具顯示，所以
不能只看 event identifier 推論 `main` 寫不寫。每一個形狀都在同一帳號、用 #537 之前的 binary 再做一次（另一個標題），比較
兩版在第 4 步寫了幾個事件。

1. 用 `--cli` 在 GA 建一個開始於約六年前、不設結束的每週系列（自己的標題）。
2. session：`delete_event` span `this` 刪掉約五年前的一個場次（它在整個系列刪除的擷取視窗之外，同 #321 第 4 步）→
   `delete_event` span `all` → `undo`：系列依規則回來，那個五年前的時段也回來。用 session 的 `list_events`（只列 GA）
   記下重建系列的 id（之後只比對是否相同，不寫進任何公開文字）。
3. session：`move_events_batch` 用重建系列的 id、span `all` 搬到 GB，記下 `id_changed` 與新 id；再 `undo` 搬回 GA，記下回應
   是否有 `(new ID: …)`。搬移或搬回被拒絕時，記下訊息（寫進 #537 的只照本節最後一段），這一步不算數。
4. session：先看 `undo_history`，最上面要是第 2 步那筆單一場次刪除；再 `undo`：回應是「already restored by its series」、
   什麼都沒寫；用 session 的 `list_events`（只列 GA，範圍含那一天）讀回那天只有重建系列的一個場次。`main` 那一版若也寫 0 個，
   記成「兩版都判為已佔」回報到 #537：搬回後 event identifier 或 UID 有一個沒變時（假設的情況，例如 event identifier 換了、UID 沒換；
   #435 在 Google 帳號內對一次性事件量到的是兩者都換），
   `main` 也認得出系列，這個形狀分不出兩版，但不表示沒有改名。
5. 前提量過的變體（#484 量過 Google 帳號內改行事曆會換 identifier）：重做第 1、2 步（另一個標題），第 3 步改成 session 的
   `update_event` 用重建系列的 id、span `all`、`calendar_name` 為 GB，再用回應裡的 id 做一次 `calendar_name` 為 GA（兩次都是
   順向的更新）。這兩次各留下一筆循環事件更新的標記，在單一場次刪除那筆之上：先 `undo` 兩次，每次都以循環事件更新的訊息拒絕並
   丟棄該筆（什麼都不寫），再做第 4 步。記下兩次更新的 `id_changed`。任一次更新被拒絕時，記下訊息，這一形狀不算數。
6. 跨帳號：開放式或跨約五年以上的系列，整串搬到另一個帳號會先被 #503/#506 拒絕（不是 #511），記下拒絕訊息，這一形狀不算數。
   改用有結束、全長約四年半的每週系列：第一場在第 2 步的整個系列刪除之前約 1500 天（約四年一個月），`end_date` 在那次刪除之後
   約 180 天。擷取視窗從 `end_date` 加一天往前 1460 天起，也就是刪除之前約 1279 天（約三年半；`deleteWindow` 取刪除前 1094 天與
   這個值較早的一個）。第 2 步刪掉刪除之前約 1400 天（約三年十個月）的一個場次，在視窗起點之前約 120 天，整個系列刪除的 undo
   會依規則把它帶回來。第 3 步改成搬到另一個帳號的拋棄式日曆再搬回 GA；被 #503、#506
   或 #511 拒絕時記下訊息，這一形狀不算數。其餘同第 4 步。

沒有量過：檢查讀別名所在的行事曆與 UID 時，用的是本 server 持有的 store。刷新通常是 undo 讀記錄的行事曆時（就在檢查之前）要求的：
只在本 server 的呼叫於上次要求刷新之後把 store 標成過時時才要求（寫入會標記，有些失敗的寫入與讀取也會；這個標記在要求刷新時就清掉，不是在刷新跑完時）；
那次讀取沒找到行事曆時，先把 store 標成過時再讀一次，這次讀取就會要求刷新。刷新在背景
執行，列出 holder 與查 `storedEvent` 都不等它。所以外部程式（行事曆 App、同步）搬走系列之後，檢查讀到的可能是舊狀態。

**列出 holder 的舊狀態（另做一輪，不需要 Google 帳號）**：這一輪不用 GA、GB，也不接在上面的步驟之後。這一輪不改名：重建的系列靠
`main` 的重建紀錄以 event identifier 對上，所以只量列出 holder；查 `storedEvent` 會不會讀到舊狀態，這一輪量不到，維持沒有量過。
這一輪在搬移之前用掉本 server 寫入留下的刷新要求（第 c 步），再看 undo 列出 holder 時讀到什麼。
第 c 步要求的刷新在背景執行，何時跑完這一輪看不到；undo 時有沒有再要求刷新，這一輪也看不到（讀行事曆沒找到時，不論標記原本如何，都會先標成過時再讀一次，那次讀取會要求刷新）。
不必用 #537 之前的 binary 再做：兩版列出 holder 的方式相同。下面的結果都是從程式推的，沒有量過。

a. 用 `--cli` 的 `create_calendar` 在預設來源建兩個拋棄式日曆 GC、GD，名稱都含 `#537`，而且每一輪用沒用過的名稱（例如加上當天日期與序號）。
   兩次回應的 `action` 都要是 `created`；同標題的日曆已經在時（例如前一輪依收尾規則留下的），`create_calendar` 不新建，回
   `{"action": "skipped", "reason": "duplicate", …}` 和那個日曆的 id，這時停下，這一輪不算數。再用 `--cli` 在 GC 建一個開始於約六年前、
   不設結束的每週系列，標題 T 只用在這一輪。
b. session：先 `list_events`，`calendar_name` 為 GC，範圍含約五年前要刪的那一天，`fields` 同第 c 步：要讀到 T 的場次；讀不到就停下，
   這一輪不算數。要刪的那一天記為 D。再用這次讀到的 T 的系列識別碼（`list_events` 對沒被單獨修改過的場次顯示的那一個）加 `occurrence_date` D
   呼叫 `delete_event` span `this`，刪掉 D 的場次 → 用同一個識別碼呼叫 `delete_event` span `all`：兩次都要回刪除成功，
   任一次失敗就停下，不呼叫 `undo`，這一輪不算數 → `undo_history`：最上面要是 T 的整個系列刪除，不是就停下，不呼叫 `undo`，這一輪不算數
   → `undo`：系列依規則回來，D 的時段也回來。
c. session：`list_events`，`calendar_name` 為 GC，範圍只含 D，`fields` 為 `["title", "calendar", "is_recurring"]`：讀到 T 的
   一個場次。這次讀取用掉第 b 步 undo 寫入後留下的刷新要求；從這裡到第 f 步，session 只呼叫第 e、f 步寫的兩個工具。
   等至少 60 秒再做第 d 步，讓這次要求的刷新有時間在搬移之前跑完（是否跑完，這一輪看不到）。
d. 使用者本人在 Mac 前做，不可用 AppleScript 或其他腳本代替：在行事曆 App 跳到 T 的第一場（約六年前）那一天，在那一場把行事曆改成 GD，
   行事曆 App 問要套用到哪些場次時，選套用到整個系列（或這一場與之後所有場次）的那一個；記下時間。
   行事曆 App 沒有問要套用到哪些場次就改了時，在本機記下這件事，照樣做第 e 步：搬移有沒有把整個系列搬到 GD，由第 e 步的讀取決定，
   第 d 步不另外停下。
   從較晚的場次改，推得會把系列切成兩段（沒有量過），D 那一場就會留在 GC，第 e 步過不了。
e. `--cli`（新的 process）的 `list_events` 兩次，`calendar_name` 各為 GC、GD，範圍與 `fields` 同第 c 步：GC 沒有標題 T 的事件，
   GD 有標題 T、`is_recurring` 為 true 的事件。不是這樣就停下，這一輪不算數。
   session 的 `list_events` 讀的是同一個 store，可能一樣是舊的，不能拿來判定，所以前提與讀回都用 `--cli`。
   然後 session：`undo_history`（只讀紀錄，不讀行事曆）：最上面要是第 b 步那筆單一場次刪除；不是就停下，不呼叫 `undo`，這一輪不算數。
f. session：`undo`，在本機記下回應與從第 d 步到這一步經過的時間。
g. `--cli` 的 `list_events` 兩次，同第 e 步。
h. session：`list_events`，同第 c 步。它在 undo 之後才讀，只看得出 session 那時的 store，不改變上面的判定。

- 舊狀態：第 f 步回應的 `message` 以「Undone: the deleted occurrence of 'T' is already restored by its series, so nothing was written」開頭，
  第 g 步 GC 沒有標題 T 的事件、GD 仍有標題 T、`is_recurring` 為 true 的事件。
  GC 裡沒有別的系列，所以這個組合表示 undo 列出 GC 的 holder 時，讀到的是搬走之前的狀態；當時有沒有要求刷新這一輪看不到，
  所以它不表示沒有要求。回報到 #537。
  第 h 步若仍在 GC 讀到 T 的場次，表示 session 的 store 到那時仍是舊的；讀不到則只表示那時已看到搬移。
- 一次性事件：第 f 步回應的 `message` 以「Undone: restored the deleted occurrence of 'T' as a one-off event」開頭，第 g 步 GC 有一個標題 T、
  沒有 `is_recurring` 這個鍵的事件（一次性事件的輸出不帶這個鍵），GD 仍有 T 的場次。這只表示列出 GC 時沒有找到對得上的 holder：
  和「列出時已看到搬移」相符，但不是證明，所以這個結果只記下來，不解讀。

回報只照這一條，格式只有下面兩種，不得依性質相似類推第三種；
兩種都不貼回應原文，也不貼 `list_events` 的任何一列、identifier、來源名稱或行事曆名稱；細節記在本機，私下交給維護者；經過的時間只記在本機。

- (A) 走到第 f 步，而且第 a 到 e 步都符合預期：寫進 #537 的只有標題 T、判定的結果（舊狀態或一次性事件；第 f、g 步不合這兩種時寫「其他結果」），
  以及第 f 步回應的 `message` 是上面兩種開頭中的哪一種（或「其他回應」）。
- (B) 在第 a 到 e 步中的第 X 步停下（不符預期，或該步寫的停下條件成立）：寫進 #537 的只有標題 T（T 還沒建時不寫）與「第 X 步不符預期」。
  第 f 步之前停下的一輪沒有回應可以歸類。

結束時收拾第 a 步回 `created` 的日曆（這一輪停在哪一步都照做；回 `skipped` 的同名日曆不是這一輪建的，不碰）：
1. 對每一個這樣的日曆各自做第 1 到 3 步。用 `--cli` 的 `list_events` 一次，`calendar_id` 是第 a 步的 `created` 回應給的那一個（不用名稱：名稱對不上時會不分大小寫再比一次，可能讀到別的日曆），範圍從 T 的第一場那一天（T 還沒建時從執行當天之前七年）到執行當天之後一年，`fields` 同第 c 步，`limit` 10000：
   回應沒有 `truncated` 這個鍵（只有列被截掉時才帶 `truncated: true`，這時 `event_count` 大於 `events` 的列數）。有這個鍵時停下，不刪，記在本機，私下交給維護者。回應的 `message` 以「Calendar not found: 」開頭時，這個日曆已經不在，不必做第 2、3 步，不算留下的；
   回其他錯誤時沒有讀到事件，不做第 2、3 步，這個日曆留著，記在本機，私下交給維護者。
2. 用 `--cli` 依讀到的 id 刪掉標題 T 的事件：系列以它的識別碼呼叫 `delete_event` span `all`，一次性事件以它的識別碼呼叫 `delete_event`。
3. 用 `--cli` 對每一個這樣的日曆呼叫一次 `delete_calendar`，`id` 是第 a 步的 `created` 回應給的那一個，帶 `require_empty: true`：它在現在前後約 200 年內找事件，空的日曆（找不到任何事件）通過並被刪掉。
   範圍只能確認讀到的那一段，所以是否只剩這一輪的事件由這一步判定（它看得到的是上面的範圍裡、已同步到這台 Mac 的事件），不由第 1 步的讀取判定。
   回應的 `message` 以「Calendar not found: 」開頭時，這個日曆已經不在，不算留下的。被拒絕時（回應的 `message` 以「Refusing to delete the calendar:
   require_empty is set and it holds at least」開頭，表示裡面還有事件；或以「Refusing to delete the calendar」開頭的其他拒絕），以及回應是其他錯誤時
   （`--cli` 的錯誤回應是 `{"error":true,"message":"…"}`，`message` 是別的文字，例如沒有權限的說明），都不要再刪，也不要拿掉
   `require_empty` 再刪，記在本機，私下交給維護者；這個日曆照留下的處理，見本節最後一段。
4. 第 d 步把 T 搬進了 GC、GD 以外的日曆時，上面三步找不到它：由使用者在行事曆 App 刪掉那個系列，`--cli` 不去別的日曆找；在本機記下。

結果記在 #537：每個形狀只寫標題、判定的結果（用 #537 的 binary 與 #537 之前的 binary 在第 4 步各寫了幾個事件、「兩版都判為已佔」，或「這一形狀不算數」）、
兩版第 4 步的回應各是不是「already restored by its series」，以及第 3、5、6 步記下的 `id_changed`（true 或 false）與第 3、6 步搬回的回應有沒有 `(new ID: …)`（有或沒有）；
這些是真假值與計數，不是 identifier。第 3、5、6 步記下的拒絕訊息不貼原文，只寫是哪一步、哪一個形狀，以及是哪一個檢查拒絕的（它的 issue 號，例如 #503、#506、#511）。
`list_events` 的列、identifier、來源名稱與行事曆名稱都不寫進 #537，細節記在本機。結束後照〈裝置檢查的拋棄式日曆與清單〉一節刪掉與查核（GA、GB 與另一個帳號的那個由使用者刪）。GC、GD 只照「列出 holder 的舊狀態」那一輪的收尾規則刪，
那裡留下、記在本機的日曆不在這裡再刪，查核時不算。

## Release gate：整串移動一個週期之後的整個系列刪除 undo（#560）

**尚未執行。** #560（策略 W，維護者 2026-12-08 的決定）讓整個系列刪除的紀錄在系列第一個時段同時記了沒改過的場次與單獨改過的場次時（`SeriesExceptions.collidesAtFirstSlot`），undo 在寫入之前從紀錄判斷（`CollisionYield.decide`）：紀錄沒有說明的規則時段（不是保留的時段、不是其他改過場次記錄的時段）至少有一個時，把那個改過的場次照其他改過的場次一樣寫回：在它的開始時間以獨立的一次性事件回來、帶著修改；系列第一個場次照規則回來；未說明的時段照原本的方式移除，單獨刪除的數目扣掉那個場次自己留下的時段（前提是那個時段在未說明的時段之中；紀錄只有開始時間，所以 undo 檢查開始時間：在視窗內，經 stand-in 時還要剛好在一個未說明的時段上。已知限制寫成可以對照紀錄檢查的條件，從程式讀出、沒有量過：(a) 每有一個記錄下來的改過場次（寫回的那個也算）自己的時段不是重建的系列在視窗內的時段，單獨刪除的數目就少一；每有一個改過場次記錄在較後一個沒改過場次的時段上、而且開始時間不在任何未說明的時段上（開始在未說明時段上的不算，#659），每多一筆記錄在另一筆紀錄也記、沒有沒改過場次佔著的時段上，或自己的時段在視窗內卻不在紀錄裡（移到視窗外一年以上的場次；舊 `/RID=` 在視窗外的場次，開始於視窗內、紀錄沒有說明的時段時會寫回，#665），就多一；(b) 這樣的場次自己的時段若是重建的系列在視窗外有的時段，它旁邊會多一個刪除前沒有的規則場次；(c) 即使沒有任何場次落在 (a)、(b)，開始於視窗外（視窗之前、之後，或兩個視窗之間）、或經 stand-in 不在未說明時段一秒之內開始的，仍被拒絕。這些限制來自紀錄只有每個改過場次的開始時間，沒有它離開的時段；記錄那個時段的工作由 #673 追蹤。回答給出數目，並說它可能差一個或更多；紀錄裡還有其他改過的場次時，再說可能因其中每一個而差一，多或少都有可能。這個 gate 的步驟不涵蓋這些形狀）；一個都沒有時、改過的場次開始於視窗外、經 stand-in 時不在未說明的時段上開始、第一個時段記了不只一個改過的場次、規則不處理時、或經 stand-in 讀到的紀錄在系列有一條規則以次數結束（旁邊另有沒有結束的規則也算）或那個改過的場次開始於 stand-in 之前時（#662），undo 被拒絕：什麼都不寫、紀錄保留；批次裡有這樣的成員時，整批在讀任何日曆之前就被拒絕，`restore_available` 也一樣。`undo_history` 依同一個判斷列出這筆紀錄會被拒絕，或改過的場次會以帶修改的一次性事件回來。整個系列刪除給 `undo_note`（`RulesAloneOnUndo.collision`，不帶數目），說 undo 會怎麼做，經 stand-in 的實際刪除也給（從紀錄判斷）；dry run 經 stand-in 不給。判斷、restore 與預告只有純函式、記憶體內 store、handler 與原始碼釘選的測試。結果依賴三件只從程式讀出來、工具也看不到的事：移動之後 store 把沒改過的第一個場次記在第一個時段；undo 重建的系列讀回時開始時間等於記錄的開始時間；刪除走的是系列物件還是 stand-in。工具的輸出看不到這三件事（`list_events` 沒有 occurrence date，刪除與 undo 的回應也不說走哪條路），所以這個 gate 只比對看得到的結果，不判定內部原因。

路徑由步驟決定：第 1、2 步沒有刪過任何場次，系列物件照常可讀，預期走系列物件；第 3、4 步先單獨刪掉移動後的第一個場次，依 #326、#335（第一場被刪除的系列，經第一個剩下的場次讀取；#335 的 release gate 第 2 步就是這個刪除）預期走 stand-in。工具不顯示路徑，所以路徑是依步驟預期的，不是觀察到的。

undo 是 stateful，`--cli` 走不到（見上表），所以**出 #560 的那個版本打 tag 之前**，在重啟後的 session MCP 上做，先做行為探測：session 的 `delete_event` 工具說明含 `the edited occurrence comes back as a separate one-off event at its start, with its edit`（#560 寫回的版本加入），沒有就停下，測試表面不是新版。

**每一步用自己的拋棄式 iCloud 日曆**，名稱含 `#560` 與步驟號（例如 `#560 step 1`），用 `--cli` 建，再用 `--cli` 的 `list_calendars` 確認來源是 iCloud：結果在本機依這一步的日曆名稱過濾，只看那一列的來源，其他日曆的名稱、ID 與帳號不顯示、不記下（不是 iCloud 就停下，記成測試環境的問題）。系列的建立、改標題、單獨刪除與整串移動都用 `--cli`（不進 session 的 undo stack）；刪除與 undo 在 session MCP 上做；讀回一律用 `--cli` 的 `list_events`，只列這一步的拋棄式日曆，範圍從第一場前一天到最後一場後兩天，每次記下每一筆的 `title` 與 `start_date`。每一步都有兩次讀回：**刪除之前**（setup 完成後；與步驟寫的形狀不符就停下，這一步不算數，不要把 setup 的失敗當成 undo 的失敗）與 **undo 之後**。刪除之前的讀回之後，再用 session 的 `list_events`（只列這一步的拋棄式日曆，同一個範圍）逐筆比對每一筆的 `(start_date, title)` 與 `--cli` 的讀回相同（不只比場次數與標題：整串移動沒傳到 session 時，場次數與標題可能一樣、日子卻不同）；不同（跨 process 的寫入沒傳到長駐 process 的 store，#287、#511 的同一種檢查）就停下，這一步不算數。

**量測期間沒有別的寫入者**：session MCP 的 undo 歷史是這個 session 共用的，量測期間不讓同一個 session 的其他代理、其他工作或排程寫行事曆或提醒事項（同 #544 第 14 列的前提）；否則下面的檢查與 `undo` 之間可能插進別人的紀錄，`undo` 或 `discard_id` 就會作用在那筆上。

**每次 `undo` 或 `discard_id` 之前**，緊接著（中間不做別的呼叫）：確認 session 的 `delete_event` 回應是 `action: deleted`，並重讀 `undo_history` 確認最上面那筆是這一步的整個系列刪除（`discard_id` 前確認那筆的 id 就是要移除的那筆），記下它列出的說明；`undo_history` 會回傳這個 session 的每一筆紀錄，只看這一步需要的最上面那筆，其他紀錄的說明（可能是使用者真實行事曆的標題）不讀進紀錄、不抄下、不回報；任一項不符就停下，不呼叫 `undo`，這一步不算數（否則 undo 會作用在較舊的紀錄上）。**`undo` 被拒絕時**，這一步的最後一個動作是 `undo` 帶那筆紀錄的 `discard_id` 移除它，再用 `undo_history` 確認它已不在最上面。

1. **每日 +24 小時、經系列物件**（2026-11-17 在 `main` 量過的是每日、十場、有結束日的系列往後移一天；那次的結束日落在哪一天、移動時怎麼寫 `recurrence` 沒有記下，這一步照這裡寫的做）：`--cli` 建 `Asia/Taipei` 06:00 起、每日、十場、`end_date` 為第十場當天的系列，標題用固定的拋棄式標題 → `--cli` `update_event` span `this` 把第二場（第二天）改成另一個拋棄式標題 → `--cli` 用系列 ID、span `all`，`start_time` 為第二天 06:00，同一次呼叫帶 `recurrence`（每日、`end_date` 往後一天，所以仍是十場）。不帶 `recurrence` 時 #509 預期會拒絕，這個形狀沒有試過 → 讀回（刪除之前）：十個場次從第二天起，第三天是改過的標題 → session：`delete_event` span `all`，記下回應的 `undo_note` → 檢查上面的兩項 → `undo`，記下回應 → 讀回（undo 之後）。
   預期：`undo_note` 是 #560 寫回的那句（`Undo is expected to restore this series with its recorded exceptions:`，含 `as a separate one-off event at its start, with its edit`）、沒有數目；`undo_history` 那筆的說明含 `comes back as a separate one-off event at its start, with its edit (#560)`；undo 回應是依例外還原（`Restored from the series rules with its exceptions`），`0 occurrence(s) deleted on their own earlier stayed deleted, 1 occurrence(s) edited on their own came back`，結尾是 `Of those one-off events, 1 is an occurrence edited on its own whose record named the series' first slot`，沒有「first occurrence was edited or deleted on its own」那句；讀回十個事件，和刪除之前的讀回逐筆相同：**第三天**是改過的標題（一次性事件），其他九天是原本的標題。
1b. **同第 1 步，另有一個場次被單獨刪除**（沒有量過）：同第 1 步，整串移動之後再用 `--cli` `delete_event` span `this` 刪掉移動後的第五場（第六天）→ 讀回（刪除之前）：九個場次，第三天是改過的標題、第六天沒有場次 → 其餘同第 1 步。
   預期：`undo_note` 是 #560 寫回的那句；undo 回應是依例外還原，`1 occurrence(s) deleted on their own earlier stayed deleted, 1 occurrence(s) edited on their own came back`，結尾同第 1 步；讀回九個事件，和刪除之前的讀回逐筆相同（第三天是改過的標題，第六天沒有場次）。
2. **每週 +7 天、經系列物件**（沒有量過）：同第 1 步，換成每週、六場、`start_time` 往後七天、`end_date` 往後七天。預期同第 1 步，讀回六個事件，和刪除之前的讀回逐筆相同（**第三週**那天是改過的標題）。
3. **每日 +24 小時、經 stand-in、以結束日結束**（沒有量過）：`--cli` 建同第 1 步的系列 → `--cli` 把第三場（第三天）改標題 → `--cli` 用系列 ID、span `all` 往後移一天（同第 1 步帶 `recurrence`）→ `--cli` `delete_event` span `this` 刪掉移動後的第一場（第二天）→ 讀回（刪除之前）：九個場次從第三天起，第四天是改過的標題 → session：`delete_event` span `all`（系列 ID），記下回應 → 檢查上面的兩項 → `undo`，記下回應 → 讀回（undo 之後）。
   預期：刪除的 `undo_note` 是 #560 寫回的那句（經 stand-in 的實際刪除從紀錄判斷）；undo 回應同第 1 步（依例外還原、`0 … stayed deleted, 1 … came back`、結尾是寫回的那句）；讀回從第三天起的九個事件，和刪除之前的讀回逐筆相同（**第四天**是改過的標題），第二天沒有場次。
4. **每日 +24 小時、經 stand-in、以次數結束**（沒有量過）：同第 3 步，但建立時用 `occurrence_count: 10` 取代 `end_date`，移動時的 `recurrence` 也帶 `occurrence_count: 10`。讀回（刪除之前）同第 3 步。
   預期：刪除的 `undo_note` 是 #560 拒絕的那句（`Undo of this series is refused, writing nothing and keeping its entry`，原因是規則以次數結束）；`undo_history` 那筆的說明含 `undo will be refused, writing nothing`；undo 被拒絕，回應以 `Cannot undo the deletion of the recurring event` 開頭、說明同一個原因、以 `call undo with discard_id set to its id.` 結尾；`undo_history` 最上面仍是那筆整個系列刪除；讀回（undo 之後）沒有任何場次（什麼都沒寫）。接著照上面的規則用 `discard_id` 移除它。
5. **清理**（每次都做，前面任何一步停下也做）：先看 `undo_history` 最上面那筆（其他紀錄同上不抄下），若是這次 gate 的紀錄，逐筆用 `discard_id` 移除（每次 `discard_id` 之前都緊接著重讀 `undo_history`，只看最上面那筆，確認是這次 gate 的）；再用 `--cli` 的 `delete_calendar` 依 ID 刪掉每一步的拋棄式日曆（不在 session MCP 上刪：那裡的 `delete_calendar` 會在 undo 歷史留下會被拒絕的紀錄，壓在使用者自己的紀錄上面）；隔一分鐘以上數兩次：`list_calendars` 的結果在本機依名稱過濾，只留下數目，名稱含 `#560` 的都是 0。

結果與預期不同時，不歸給單一原因，也不推論內部的日期：寫出哪一項看得到的結果與預期不同（`undo_note`、undo 回應、讀回，各用下面列出的回答之一）。

**公開回報（#560 是公開 repo）只寫三樣**：拋棄式場次的標題、每一步得到的是下面哪一個列出的回答、以及判定（符合預期／不符）。不寫事件 ID、來源名稱、日曆名稱，也不貼工具回應的全文：undo 的回應會帶重建事件的新 ID。回應全文、`start_date` 與讀回的紀錄只留在本機。

- `undo_note`（改寫）：#560 寫回的那句／#560 拒絕的那句（寫出原因）／帶數目的那句／沒有／其他。
- undo 的回應：依例外還原、結尾是寫回的那句（寫出維持刪除與一次性事件的數目）／依例外還原、沒有寫回的那句／只依規則重建／拒絕（寫出原因；已用 `discard_id` 移除）／其他。
- 讀回：事件數，以及和刪除之前的讀回是否逐筆相同；不同時，預期那一天是原本的標題、改過的標題，還是沒有事件。

## Release gate：整個系列搬移之後，單獨修改過的場次自己刪除的復原（#660）

**拒絕的條件**（封閉列舉，兩條都成立才拒絕，只在 #321 的檢查認為記錄的時段已被佔著時；verify r3 之後維護者 2026-12-10 的決定拿掉了開始時間的日期格條件）：紀錄是單獨修改過的場次；系列（記錄的名字、復原從它重建的、或本伺服器的改名給它的）沒有依規則的場次（識別碼不帶 `/RID=` 的一般場次）在它開始的時間開始。拒絕時什麼都不寫、保留紀錄，訊息寫出開始時間與記錄的時段。接受的代價：時段其實已經回來、以前回答已在是對的紀錄，也會被拒絕；例如被單獨移動過、時段已由系列帶回來的場次，或時段由系列依規則帶回來、而佔著那個時段的場次之後又被改過的場次。批次的復原裡，場次的成員輪到時才用同一條規則判定（批次裡有系列的成員時，那時它已經復原）：紀錄的時段沒被佔著就寫回；時段被佔著而兩個條件都成立就拒絕（`discard_id` 會放棄保留下來的整筆紀錄，連同它還留著的每個成員）；時段被佔著、但它開始的時間有依規則的場次，就照舊回答已在。例如系列沒有搬移時，系列的紀錄通常已把那個場次的時段記成單獨刪除（識別碼帶 `/RID=` 的列先於系列那一列執行），所以會寫回；整個系列搬移之後（第 7 步），紀錄指著已過時、由重建的系列佔著的時段，那個成員會被拒絕，雖然它真正的時段維持刪除。訊息只寫伺服器知道的事：開始時間、紀錄裡的時段、檢查無法判斷，並請到這兩個地方看；要手動重建，先 `discard_id` 再建立。批次裡，排在它之前復原的成員維持已復原，紀錄保留所有還沒復原的成員，包括這一個。

#660 的拒絕（`StaleSlotCheck`，經 `EventKitError.undoSlotUndecidable` 回報）只有記憶體內 store、handler 與批次 runner 的測試。它依賴的
裝置行為只在 #560 量過一次：iCloud 上整個系列搬移之後，單獨修改過的場次的 `/RID=` 仍是它原本的時段。undo 是 stateful，`--cli` 走不到（見上表），
所以**出 #660 的版本打 tag 之前**，在重啟後的 session MCP 上（行為探測確認是新 binary 之後：用第 2 步的形狀，舊 binary 回
`is already restored by its series` 或 `its restored series already has an occurrence at its slot`，新的回 `the check cannot decide whether it is already back`）做，
只用名稱含 `#660` 的拋棄式 iCloud 日曆 A、B。系列的建立、場次的修改與整個系列的搬移都用 `--cli`（不進 session 的 undo stack）；session 上只做
刪除、搬移、`undo`、`undo_history` 與 `list_events`。**每一次 `list_events`（session 或 `--cli`）都帶 `calendar_name`，只列拋棄式日曆 A 或 B**，
不讀其他日曆。每個系列用自己的標題：

1. `--cli` 在 A 建從下週開始、每天 10:00、6 次、`end_date` 在最後一場之後一週的系列 → `--cli` 用系列 id、span `this`、第二場的
   `occurrence_date` 只改 `title` → `--cli` 用系列 id、span `all` 把 `start_time` 往後移 24 小時（`end_time` 對應）→ `--cli` 的 `list_events`
   （`calendar_name` A）記下改過標題那一場的開始，以及它的 id 的 `/RID=` 讀成時刻是否等於搬移後第一場的開始（只記「等於／不等於」）。不等於就停下來，
   後面各步不算數。
2. session：先 `list_events`（`calendar_name` A），確認 session 看得到搬移後的系列與改過的標題（看不到就停下來，同 #287 的檢查）→ `delete_event`
   用那一場自己的 id、span `this` → `undo`：要以 `the check cannot decide whether it is already back` 拒絕，訊息寫出那一場的開始時間與記錄的時段
   （第 1 步記下的搬移後第一場的開始），結尾是
   `call undo with discard_id set to its id.`，什麼都沒寫（另一次 `--cli` 的 `list_events`（`calendar_name` A）讀回 5 場，那一場的時間仍是空的），
   `undo_history` 最上面仍是那筆刪除 → `undo` 帶它的 `discard_id` 移除。
3. 整個系列刪除夾在中間（verify r1 的 Variant A）：另建同樣的系列並做第 1 步 → session：用那一場自己的 id、span `this` 刪除 → `delete_event`
   用系列 id、span `all` → `undo`（系列重建，那一場的時間維持刪除）→ `undo`：要以同一段拒絕，什麼都沒寫 → `discard_id` 移除。
4. split 搬移：另建同樣的系列並做第 1 步 → session：`move_events_batch` 用改過標題那一場自己的 id、span `this`、`occurrence_dates` 為它現在開始的
   那一天，搬到 B（`split`）→ `undo`：要以 `Cannot undo the move of an occurrence of an event` 與 `The copy the move made was not looked up` 拒絕，
   A 仍是 5 場（`calendar_name` A）、B 有那一份副本（`calendar_name` B）→ `discard_id` 移除。
5. 對照組：在 A 另建同樣的系列，只做第 1 步的改標題、不搬移 → session：用那一場自己的 id 刪除 → `undo`：要寫回一次性事件（`restored the deleted
   occurrence … as a one-off event`），`list_events`（`calendar_name` A）讀回 6 場。再在 A 另建一個系列，用 `--cli` 把第二場單獨往後移 2 小時（不搬移系列）
   → session：用它自己的 id 刪除 → `undo`：要寫回一次性事件，`list_events`（`calendar_name` A）讀回 6 場。這兩個對照組刪掉的是記錄的時段上唯一的場次，
   時段沒有被佔著，#321 的檢查就不成立、走不到 #660 的檢查，新舊 binary 都寫回一次性事件；它們只確認系列沒被搬移時照舊寫回
   （時段被佔著、場次被單獨移動過的情況見下一步，以及 `StaleSlotRecreatedTests` 的同日移動）。
6. 同一天內的移動與整個系列的搬移（verify r3，兩種順序都要拒絕）：
   (a) 先改標題、再搬系列、再在同一天內移動：在 A 另建同樣的系列並做第 1 步 → `--cli` 用那一場自己的 id、span `this` 把它在同一天內往後移
       2 小時 → session：先 `list_events`（`calendar_name` A）→ 用那一場自己的 id、span `this` 刪除 → `undo`：要以 `the check cannot decide
       whether it is already back` 拒絕，什麼都沒寫 → `discard_id` 移除。這個形狀只依賴量過的行為（#560，以及 #428、#532：單獨修改過的場次
       保留它的 `/RID=`）。
   (b) 先在同一天內移動、再搬系列：在 A 另建同樣的系列 → `--cli` 用系列 id、span `this`、第二場的 `occurrence_date` 把它在同一天內往後移 2 小時
       （`start_time`、`end_time`）→ `--cli` 用系列 id、span `all` 把系列往後移 24 小時 → `--cli` 的 `list_events`（`calendar_name` A）記下改過時間
       那一場現在的開始在第幾天（第三天的 12:00 是跟著系列搬移了，第二天的 12:00 是沒有跟著），以及它的 id 的 `/RID=` 讀成時刻是否等於搬移後第一場
       的開始（只記「等於／不等於」）→ session：先 `list_events`（`calendar_name` A）→ 用那一場自己的 id、span `this` 刪除 → `undo`，記下它回答哪一種：
       - 回 `the check cannot decide whether it is already back`（拒絕）：符合現在的規則；接著 `undo` 帶它的 `discard_id` 移除，再做下一步。
       - 回 `restored the deleted occurrence … as a one-off event`（寫回）：記錄的時段沒有被佔著（例如 `/RID=` 跟著系列搬移了），回報到 #679。
       - 回 `its restored series already has an occurrence at its slot`（照舊回答）：與現在的規則不符（那一場的開始沒有依規則的場次時應拒絕），回報到 #660。
       改過時間的場次會不會跟著系列搬移沒有量過（#560 只量過改標題的），「跟著／沒跟著」與「等於／不等於」連同判定回報到 #679。
7. 以自己的 id 和系列一起刪掉的場次（`delete_events_batch`，`recreateDeletedEvent` 那條路）：在 A 另建同樣的系列並做第 1 步 → session：先
   `list_events`（`calendar_name` A）→ `delete_events_batch` 的 `event_ids` 帶 `[改過標題那一場自己的 id, 系列 id]`、span `all`、`dry_run: false`
   （預設是 dry run）→ `undo`：批次先復原系列（重建，那一場的時間維持刪除），再以 `failed before anything of it was written (the check could not decide
   whether it is already back)` 停下；`list_events`（`calendar_name` A）讀回重建的系列 5 場、那一場的時間是空的；`undo_history` 最上面是只剩那一場的
   批次紀錄（還沒復原的成員，包括這一個）→ 再 `undo`：同一段拒絕、什麼都沒寫 → `discard_id` 移除。

**回報到 #660 與 #679 的內容**（公開 issue）：只寫每一步的判定（符合／不符合，及不符合時是哪一句預期沒出現）、場次數、第 1 步的「等於／不等於」與第 6 步 (b) 的「跟著／沒跟著」「等於／不等於」；不貼工具的
原始輸出、id、`/RID=` 數字，也不寫拋棄式日曆以外的任何日曆名稱。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上數兩次殘留，每次都是 `list_calendars` 的
結果在本機依名稱過濾後只留下數目，名稱含 `#660` 的都是 0。

## Release gate：availability 的 undo（#657）

#657 的寫入在 iCloud 上用本機簽章的 build 以 `--cli` 量過（2026-12-12，結果見 #657）。undo 是 stateful，`--cli` 走不到（見上表），
而 #236 的 guard 會比對 `availability`。這一節**不擋 tag**；出 #657 的版本之後，在重啟後的 session MCP 上（行為探測：`create_event`
帶 `availability` 時回應有 `availability`），只用名稱含 `#657` 的拋棄式日曆：

1. `create_event` 一次性全天事件帶 `availability: free` → 等至少 60 秒、什麼都不改 → `undo` 要刪掉它。以 `availability` 拒絕，
   就是同步後值變了，記下讀回的值回報到 #657。
2. `create_event` 一次性事件不帶 `availability` → `update_event` 帶 `availability: free` → `undo`：用 `--cli` 的 `list_events`
   （只列這個日曆）讀回原本的值。
3. `update_event` 帶 `availability: free` → 用 `--cli` 改標題 → `undo` 帶 `keep_later_edits: true`：`availability` 回到原本的值，
   標題是 `--cli` 寫的。
4. 有 Google 或 Exchange 帳號時（沒有就記成無法執行），在該來源手動建的拋棄式日曆上 `create_event` 帶 `tentative`，記下回應的
   `availability` 與 `availability_note`，再用 `--cli` 讀回。

結果記在 #657。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#657` 的都是 0。

## Release gate：交通時間的 undo（#628）

#628 的寫入、讀回、整串與複製在 iCloud 上用本機簽章的 build 以 `--cli` 量過（2026-12-12，結果見 #628）。undo 是 stateful，`--cli`
走不到，而事件快照現在記錄交通時間、#236 的 guard 也比對它（`travel_time`）。這一節**不擋 tag**；出 #628 的版本之後，在重啟後的
session MCP 上（行為探測：`create_event` 帶 `travel_time_minutes` 時回應有 `travel_time_minutes`），只用名稱含 `#628` 的拋棄式日曆：

1. `create_event` 一次性事件帶 `travel_time_minutes: 30` → 由使用者在 Calendar.app 看這筆事件，記下是否顯示交通時間（不算通過條件）→
   用 `--cli` 的 `list_events` 讀一次並記下 `travel_time_minutes`（有沒有讀到）→ 等至少 60 秒、什麼都不改 → 再讀一次並記下 → `undo` 要刪掉它。
   以 `travel_time` 拒絕時，比對的是 MCP 存檔後的快照與 undo 當下讀到的值（到整秒，任一邊讀不到時不比），兩次 `--cli` 讀值只是診斷資料（分鐘相同、秒數不同也會被拒絕）；把兩次讀值與拒絕訊息回報到 #628。
2. `create_event` 不帶 → `update_event` 帶 `travel_time_minutes: 45` → `undo`：用 `--cli` 的 `list_events`（只列這個日曆）讀回沒有
   `travel_time_minutes`。
3. 帶 30 分鐘的事件 → `delete_event` → `undo`：重建的事件讀回 30。
4. `update_event` 帶 45 → 用 `--cli` 改標題 → `undo` 帶 `keep_later_edits: true`：交通時間回到原本的值，標題是 `--cli` 寫的。

結果記在 #628。結束後依 id 刪掉拋棄式日曆，隔一分鐘以上 `list_calendars` 兩次，名稱含 `#628` 的都是 0。
