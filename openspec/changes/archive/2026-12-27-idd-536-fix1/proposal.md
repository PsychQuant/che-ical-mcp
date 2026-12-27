## Problem

#536 第 1 輪 verify：跟隨與登錄是兩步，重疊的更新可能插在中間；空的 ID 有兩處沒寫清楚；跨帳號的範例寫得比測試做的多。

## Root Cause

兩次分開的 history 呼叫；規格沒寫空的 ID。

## Proposed Solution

更新的紀錄與跟隨併成一次 history 呼叫；空的新 ID 不寫進錯誤；範例改寫成測試做的事。

## Non-Goals

- 事件那邊的同一種重疊。

## Success Criteria

`ReminderListChangeFollowTests` 通過，並補量「先丟掉搬移的紀錄再 undo」。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: 提醒事項的紀錄跟著清單改變後的 ID

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/UndoManager.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/EventKit/ExistingReminderSave.swift`、`README.md`、`README_zh-TW.md`、`CHANGELOG.md`
