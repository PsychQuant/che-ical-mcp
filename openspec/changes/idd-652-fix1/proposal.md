## Why

#652 第 1 輪 verify（issue 留言 7461159938）找到一個 Blocking 與幾個 LOW，全都是文字與程式不一致：

- **Blocking（F3）**：#550 release gate 依 id 種類寫拒絕的時機。`updateEvent` 的分法是解析出的物件有沒有自己的重複規則：沒有時在 `EventKitManager.swift` 建 `oldSnapshot` 之前檢查那個物件；有時（必須帶 `occurrence_date`）檢查它選出的場次，在 snapshot 之後、指定欄位之前。canonical spec 已經這樣分。
- **F4**：「use Calendar for those」也涵蓋改成全天，沒有任何量測支持；重複規則那一則拒絕（`recurrenceChangeOnOccurrenceRefused`）自己給的是經系列識別碼的路。`calendar_name` 那一則給的路（同帳號：`move_events_batch` 帶 `occurrence_dates`）在 `/RID=` 讀成兩種的場次上沒有量過，跨帳號時給的是整個系列的路；`update_event` 說明沒有這個指引。
- **條件的寫法**：文字把「時差不是 0」寫成條件，像是 server 認得原本的時間。條件是 `/RID=` 數字讀成兩個不同的瞬間，時差只是解釋。
- **span `this` 的三則拒絕**：它們看 `isDetached`（`onOccurrence`），#550 的拒絕也看呼叫端 id 裡的 `/RID=`，文字不該無條件承諾那三則拒絕。
- CHANGELOG #652 條目的標題、F1、#550 訊息、時態與空行；常數上方的註解；wiring pin 看不到字串插值。

## What Changes

- 兩個 #532 常數與 #550 訊息：條件改成「那次呼叫要儲存或刪除的場次在識別碼或外部識別碼結尾有 `/RID=` 數字，而那些數字當成瞬間與當成寫成 UTC 的原本牆上時間讀，在這台 Mac 上是兩個不同的瞬間（時差不是 0 時就是如此）」；span `this` 的三則拒絕只在 store 把那個場次回報為單獨修改過時才說，並說這些文字不重述那些訊息給的路及原因；拿掉「use Calendar for those」。
- `move_events_batch` 不寫進這些文字：那條路需要呼叫端自己算出 `occurrence_dates` 的那一天，spec 與 PR #648 r3 的規則排除這種路；CHANGELOG 寫明理由。
- 同樣的改動寫進 `Server.swift` 兩則說明（`update_event` 加上 `calendar_name` 那一則的指引）、README 中英文、CHANGELOG、gate 第 8 格與 spec。
- #550 gate 依物件有沒有自己的規則寫時機，並說 gate 的 iCloud 步驟走第一條路、第二條路沒有量過；spec 加一句與一個 Example，測試在修正前的 commit 上會失敗。
- 註解、CHANGELOG、wiring pin。

## Non-Goals

- 不改任何條件、順序或寫入。
- 不量 `move_events_batch` span `this` 在這種場次上的行為（要裝置）。
- 不改第一個 change（`idd-652-floating-refusal-texts`）的封存內容。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 同兩條 requirement；第二條加上 gate 的寫法與一個 Example。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`、`Sources/CheICalMCP/Server.swift`（字串與註解）；`README.md`、`README_zh-TW.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`；測試 `EditedOccurrenceAddressTests`、`EditedOccurrenceAddressWiringTests`、`FloatingFollowingUpdateTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`
