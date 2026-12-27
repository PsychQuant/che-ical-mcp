## Problem

第 4 輪驗證：跳過的時間沒有寫上限，查無事件的範例沒有分讀取與復原。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

寫明最多一天；查無事件時讀取照列出的給、復原拒絕，各有一列；沒有識別碼的場次也當成查無事件。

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
- Affected code: `Sources/CheICalMCP/EventKit/ListedEventEnd.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Tests/CheICalMCPTests/ListedEventEndTests.swift`
