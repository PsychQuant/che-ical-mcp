## Problem

識別碼帶 `/RID=`、沒有自己的規則、又沒被回報成 detached 的場次，在 #564 的拒絕與 undo 的分類裡被當成一次性事件（#710）。

## Root Cause

這幾處只看 `isDetached`，其他檢查看的是 `isDetached` 或 `/RID=`。

## Proposed Solution

都改用 `DetachedOccurrenceSpan.addressesOneOccurrence`。

## Non-Goals

- 列出場次時分辨沒改過與單獨改過的場次（那裡看的是列出的事件自己的 `isDetached`）。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: one test of an occurrence of a series
- `timed-occurrence-all-day`: which occurrences the refusal covers

## Impact

- Affected specs: `edited-occurrence-addressing`、`timed-occurrence-all-day`
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift`、`EventKitManager+UndoGuard.swift`、`DeleteUndo.swift`
