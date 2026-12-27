## Problem

第 3 輪驗證：確認時沒有看讀到的場次是否仍是全天；換識別碼那一列沒有從工具回覆檢查。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

仍是全天的場次不算確認；測試比對最後讀到的物件，並從 update_event 的成功回覆檢查 occurrence_id。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `timed-occurrence-all-day`: An occurrence made timed has the times asked for

## Impact

- Affected specs: `timed-occurrence-all-day`
- Affected code: `Sources/CheICalMCP/EventKit/SplitOccurrenceTimes.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Tests/CheICalMCPTests/SplitOccurrenceTimesTests.swift`
