## Problem

第 2 輪指出：找到的事件已不再重複時仍會列出另一個日曆；#537 的例外說明把提示寫成一定會有；同一個日曆裡共用 external identifier 的別的系列分不出來，規格沒寫；批次的提示沒說要逐筆看；範例測試仍有兩處太寬。

## Root Cause

查位置時只看日曆，沒看事件是不是系列；規格兩處沒寫條件。

## Proposed Solution

只有仍是系列（或系列的場次）的事件才算找到；規格與批次的提示補上；測試直接排除提示的字句。

## Non-Goals

- 分辨同一個日曆裡共用 external identifier 的系列。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: when the series counts as found, and what the batch says

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`、`EventKitManager+SeriesExceptions.swift`、`UndoEventOutcome.swift`
