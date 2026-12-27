## Problem

#536 第 2 輪 verify：重疊的更新仍可能留下舊的 ID；空的 ID 也改變了 `complete_reminder` 的錯誤，規格都沒寫。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

規格寫明只保證不重疊的呼叫，以及空的 ID 在兩個工具的錯誤裡都不當成新 ID；一般 undo 的釘選加上順序。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: Reminder records follow the identifier a list change gave

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Tests/CheICalMCPTests/ReminderListChangeFollowTests.swift`
