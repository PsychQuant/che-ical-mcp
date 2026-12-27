## Problem

第 1 輪驗證：剛好 27 小時的邊界沒有查，範例的長事件起點其實在秋季回撥之後，取回的事件也沒有確認仍在同一個行事曆。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

邊界算在內，範例改成真的跨過秋季回撥，取回的事件要在同一個行事曆；刪除系列的紀錄只查這個系列修改過的場次。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `listed-event-end`: A listed event over a change to summer time has its stored end

## Impact

- Affected specs: `listed-event-end`
- Affected code: `Sources/CheICalMCP/EventKit/ListedEventEnd.swift`、`Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift`、`Tests/CheICalMCPTests/ListedEventEndTests.swift`
