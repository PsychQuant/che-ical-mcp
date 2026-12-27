## Problem

系列被復原重建（連同已刪除場次的時段）之後，若整個搬到別的日曆並留在那裡，復原單一場次的刪除只在原日曆找，會寫出第二個事件，而回答沒有提。

## Root Cause

`SeriesExceptionsUndo.seriesHoldsSlot` 只列出場次當初所在的日曆。

## Proposed Solution

寫入之前，用系列的 event identifier 找它現在所在的其他日曆，並看那裡有沒有同一時段的場次；有就在回答裡說明。寫入的內容不變。

## Non-Goals

- 改成不寫入。這是另一個選項，紀錄在 Diagnosis 的 Choice Default Record，由維護者決定。
- 只靠 external identifier 認系列：別的日曆裡可能有共用同一個 external identifier 的無關系列。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the answer when the series holds the slot in another calendar

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`、`SeriesExceptionsStoreSource.swift`、`UndoEventOutcome.swift`、`DeleteUndo.swift`、`DeleteUndoFollow.swift`
