## Problem

undo 用一個未公開的欄位寫回交通時間，寫不進去時不會說；搬移時做的複本還會被刪掉，而它可能是唯一有那個值的一份。更新之後讀不到交通時間時，undo 的拒絕訊息說是有人改過（#714）。

## Root Cause

寫回是盡力而為，沒有重讀；拒絕訊息只有「被改過」一種說法。

## Proposed Solution

一次 undo 期間記下寫回的交通時間，存檔後重讀，讀不回來就在回應裡說明，並保留複本。拒絕訊息另外寫一種。

## Non-Goals

- 做到一半停下的批次 undo：錯誤訊息裡不列出交通時間。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-travel-time`: what an undo says about a travel time

## Impact

- Affected specs: `event-travel-time`
- Affected code: `Sources/CheICalMCP/EventKit/TravelTimeRestoreLog.swift`、`UndoManager.swift`、`UndoKeepLaterEdits.swift`、`MoveByCopyUndo.swift`、`UndoGuardErrors.swift`、`EventKitManager.swift`
