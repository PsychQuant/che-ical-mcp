## Why

PR #648（Refs #549、#550）第 5 輪 verify 留下四個只關於文字的 LOW finding（#652）。文字與 `main` 上的程式說的不一樣：

- **F1**：`README_zh-TW.md` 的 #549 刪除段落與 release gate 第 8 格的刪除那一條沒有寫「計時」。`DetachedOccurrenceSpan.readsTwoWays` 不拒絕全天的場次。
- **F2**：#532 的兩則文字（`EditedOccurrenceAddress.floatingUpdateRefused`、`floatingRefused`）、`update_event` 與 `delete_event` 的工具說明、README 中英文都把「這台 Mac 的時差不是 0」寫成足夠的條件。`readsTwoWays` 還要在那次呼叫要儲存或刪除的物件上，從識別碼或外部識別碼結尾讀到 `/RID=` 數字（`UndoPostState.originalSlot`）；讀不到時這個檢查不拒絕。#532 的比對只看 `<series id>/RID=` 前綴，不讀數字。
- **F3**：#550 的 release gate 說拒絕在讀紀錄之前。經系列 id 加 `occurrence_date` 時，`updateEvent` 先從系列建好 `oldSnapshot`，才找出並檢查那個場次。兩條路都不指定欄位、不儲存、不記 undo。
- **F4**：「span 'this' takes no recurrence rule, calendar_name or all_day … use Calendar for those」比程式寬，也跟伺服器自己的單一場次搬移路線不一致。程式在單一場次上拒絕的是：重複規則或 `clear_recurrence`（`refusesRecurrenceChangeOnOccurrence`）、把計時場次改成全天（#564，`refusesAllDayOnTimedOccurrence`）、換成別的日曆的 `calendar_name`（#426，`refusesCalendarOnOccurrence`，它自己的訊息 `occurrenceCalendarReason` 會說怎麼搬）。目前日曆的 `calendar_name` 照常接受。

## What Changes

- `floatingUpdateRefused`、`floatingRefused`：寫出完整條件（計時、沒有自己的時區、那次呼叫要儲存或刪除的場次在識別碼或外部識別碼結尾有讀得到的 `/RID=` 數字、時差不是 0），並說沒有這些數字時這個檢查不拒絕。
- `floatingUpdateRefused` 與 `DetachedOccurrenceSpan.floatingFollowingUpdateReason` 的括號：span `this` 不帶重複規則或 `clear_recurrence`、拒絕把計時場次改成全天（#564），這兩項用行事曆 App；換成別的日曆的 `calendar_name` 會被拒絕，那則訊息會說改用什麼。文字裡不寫帶日期的 `move_events_batch` 呼叫（PR #648 r3；規格「no date the caller would have to work out」）。
- 同樣的改動照抄到 `Server.swift` 的 `update_event`、`delete_event` 說明，README 中英文，CHANGELOG `[Unreleased]` 的 #550 條目，release gate 第 8 格；F1 補上「計時」；F3 依路徑寫出順序。
- spec `edited-occurrence-addressing`：MODIFIED 兩條 requirement 的文字與兩個 Example 引用的常數。
- 移動所有逐字釘住的測試（`FloatingFollowingUpdateTests`、`EditedOccurrenceAddressTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`），新增 F1、F2、F3 的 pin，每個 pin 在文件中只出現一次。

## Non-Goals

- 不改任何條件、檢查順序或寫入：哪些呼叫被拒絕、何時拒絕都不變。
- 不改 #549 那一節「拒絕在讀紀錄與刪除之前」：`deleteEvent` 的兩個檢查都在 `DeletedEventSnapshots` 之前，那句是對的。
- 不量 `move_events_batch` span `this` 經這種場次自己的 id 是否被接受、用哪一天（Diagnosis 的 Residue，要裝置）。
- `delete_events_batch` 的說明已經以「whose /RID= reads as two different times」描述拒絕條件，不在範圍內；#647 另行處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 兩條 requirement 的文字對齊程式（條件含讀得到的 `/RID=` 數字；span `this` 在單一場次上拒絕的項目）。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code:
  - `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`、`Sources/CheICalMCP/Server.swift`（只有訊息字串）
  - 文件：`README.md`、`README_zh-TW.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
  - 測試：`FloatingFollowingUpdateTests`、`EditedOccurrenceAddressTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`
