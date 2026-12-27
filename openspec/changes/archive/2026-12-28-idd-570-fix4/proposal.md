## Problem

第 4 輪驗證：讀到的場次仍是全天時回覆仍說已存成有時間；下一步那一句規格沒寫；測試分不出兩種情況、沒有用實際產生的錯誤。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

回覆改說已存檔但無法確認，下一步寫進規格；測試的假物件分成兩個條件，回覆用重讀那一段產生的錯誤。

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
