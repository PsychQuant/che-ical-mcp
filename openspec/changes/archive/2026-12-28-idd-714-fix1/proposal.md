## Problem

第 1 輪驗證指出：搬移的 undo 把同一個交通時間讀了三次，可能先刪副本再說沒有還原；找不到副本時也提醒「移除前先看過」，規格沒有寫；清除交通時間而寫入失敗、又讀不到時沒有警示；三個標記的測試自己做了要檢查的決定。

## Root Cause

每個要用結果的地方各自再讀一次；寫入的結果沒有留下；保留副本的決定寫在只有 EventKit 才走得到的地方。

## Proposed Solution

每個值在存檔後只讀一次，刪副本與回答用同一個結果；記下寫入的結果；找不到副本時也提醒，寫進規格（那個回答本來就請使用者自己去移除）；保留副本的決定移到不需要 store 的函式。

## Non-Goals

- 不改其他拒絕的文字。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-travel-time`: a restored travel time is read once, and which answers of a move's undo mention the copy

## Impact

- Affected specs: `event-travel-time`
- Affected code: `Sources/CheICalMCP/EventKit/TravelTimeRestoreLog.swift`、`Sources/CheICalMCP/EventKit/MoveByCopyUndo.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/EventKit/UndoBatchPartialRestore.swift`
