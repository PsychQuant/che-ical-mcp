## Problem

第 1 輪指出：刪除的紀錄用事件回讀的 ID 判斷，不是呼叫者用的 ID；更新之後的 undo 分類改讀存檔前的狀態；拒絕改重複規則時，回答寫的是哪一種 ID 也變了，規格沒有寫；檢查接線的測試只比對引數的開頭。

## Root Cause

共用的判斷只統一了條件，沒有寫明用哪一個 ID、在什麼時候問。

## Proposed Solution

判斷一律用找到事件的那個 ID；更新的 undo 分類在存檔後再問一次；規格寫明拒絕的回答說哪一種 ID；測試比對整個呼叫。

## Non-Goals

- 其他讀 `isDetached` 的地方：它們讀的是系列列出的場次，不是呼叫者指定的事件。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: which identifier is asked about, and when

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/DeleteUndo.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Tests/CheICalMCPTests/OneOccurrenceTestWiringTests.swift`
