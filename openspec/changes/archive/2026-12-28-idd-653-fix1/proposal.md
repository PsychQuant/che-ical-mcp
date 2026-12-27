## Problem

第 1 輪指出：多改了整個系列重建時的文字；提示建議刪除，但那裡的場次可能是另一場；系列在別的日曆找到後，只靠該日曆的 external identifier 才認得出的場次漏看；測試拿正式的常數驗自己；README 沒寫找不到的情況。

## Root Cause

寫入的範圍比需求大；比對場次時只用 event identifier。

## Proposed Solution

系列重建的文字改回原樣；提示只請人查看兩邊；系列在哪個日曆找到，就也用它在那裡的 external identifier 認場次；測試另寫判斷；README 與規格補上條件。

## Non-Goals

- 找出別的 app 換了新 identifier 的系列。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: how the occurrence there is recognized, and what the answer does not say

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`、`SeriesExceptionsStoreSource.swift`、`SeriesExceptions.swift`、`DeleteUndo.swift`、`UndoEventOutcome.swift`
