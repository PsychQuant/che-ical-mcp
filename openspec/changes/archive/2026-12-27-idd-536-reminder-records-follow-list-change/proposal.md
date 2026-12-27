## Problem

`update_reminder` 把提醒事項搬到另一個帳號的清單後，它得到新的 ID，搬回來的 undo 又給一個。較舊的 undo 紀錄還記著舊的 ID，所以下一次 undo 回「找不到」（#536，2026-12-27 在 iCloud 與 Exchange 之間兩個方向都重現）。

## Root Cause

`replaceReminderIdentifier` 只有刪除的 undo 會呼叫；`updateReminder`、它的 undo、帶 `keep_later_edits` 的 undo 都沒有，後兩者也沒有讀存檔後的 ID。

## Proposed Solution

這三個寫入在 ID 改變時把較舊的紀錄移到新的 ID；兩個 undo 的回應結尾附上新的 ID。

## Non-Goals

- 別的程式搬移的提醒事項。

## Success Criteria

兩個方向各做一次：建立、搬移、undo、undo，第二次 undo 移除那筆提醒事項。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: 提醒事項的紀錄跟著清單改變後的 ID

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/EventKit/EventKitManager+KeepLaterEdits.swift`、`Sources/CheICalMCP/EventKit/EventKitManager+ReminderCompletion.swift`、`Sources/CheICalMCP/EventKit/ExistingReminderSave.swift`、`Sources/CheICalMCP/EventKit/UndoManager.swift`、`Sources/CheICalMCP/EventKit/EventUpdateRecord.swift`、`README.md`、`README_zh-TW.md`、`CHANGELOG.md`
