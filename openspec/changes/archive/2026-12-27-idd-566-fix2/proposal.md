## Problem

第 2 輪驗證：規格沒有排除全天系列的單一場次（#570），範例少一列。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

單一場次不套用；範例加上系統換算少一小時的那一列。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `all-day-skipped-midnight`: An all-day event is read as the days it stands for

## Impact

- Affected specs: `all-day-skipped-midnight`
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/EventKit/ListedEventEnd.swift`、`Tests/CheICalMCPTests/AllDayRangeTests.swift`
