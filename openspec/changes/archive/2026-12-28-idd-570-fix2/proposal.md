## Problem

第 2 輪驗證：補寫若換了識別碼，成功的回覆仍給舊的；補寫前沒有確認讀到的識別碼就是要求的那個；失敗訊息沒有從工具回覆檢查。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

成功時回傳最後讀到的那一場；識別碼不同的事件不寫；失敗訊息從 update_event 的回覆檢查。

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
