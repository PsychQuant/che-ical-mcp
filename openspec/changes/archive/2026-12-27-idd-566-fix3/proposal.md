## Problem

第 3 輪驗證：依 ID 查詢失敗時，復原「建立系列」會把可能改過的場次當成沒改；找往前撥的時刻只看前兩次。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

查詢失敗時讀取照列出的給，復原則拒絕；範圍內每一次往前撥都算。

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
- Affected code: `Sources/CheICalMCP/EventKit/ListedEventEnd.swift`、`Sources/CheICalMCP/EventKit/UndoPostStateGuard.swift`、`Tests/CheICalMCPTests/ListedEventEndTests.swift`
