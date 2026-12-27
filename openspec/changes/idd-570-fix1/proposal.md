## Problem

第 1 輪驗證：補寫前沒有確認讀到的是分出來的那一場，第二次讀用舊的識別碼，失敗訊息說成未修正，測試沒有實跑存檔後的重讀。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

讀到的不是單獨的場次時不寫並回失敗；第二次以補寫後物件的識別碼讀；訊息改為無法確認；測試以假的儲存物件實跑重讀，並檢查工具回覆的文字。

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
