## Problem

列出系列時也會收只有外部 UID 相同的事件。第 3 次修正改成檢查每一場之後，屬於另一個系列（例如拆出去的一段）而沒有修改過的事件，也可能被這一步刪掉。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

這一步只刪修改過的場次，以及識別碼就是這個系列的場次。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `whole-series-delete`: A whole-series delete removes the occurrences its first removal leaves

## Impact

- Affected specs: `whole-series-delete`
- Affected code: `Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift`、`Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift`
