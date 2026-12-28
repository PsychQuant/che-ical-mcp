## Problem

第 1 輪指出：整批復原的摘要也改了措辭，規格沒寫；英文的批次說明可以讀成時段空著也回答已在；情境少了一個條件；README 少寫一秒；標記的測試只找片段。

## Root Cause

草稿只替單筆的回答寫了規格與測試。

## Proposed Solution

規格寫明整批的摘要；批次說明寫清楚兩種情況都要時段被佔著；測試比對整句回答與寫回的時段。

## Non-Goals

- 不改哪些紀錄會被拒絕或寫回。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the answer for an edited occurrence whose slot is held, in a batch too

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/Server.swift`、`Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`、`Tests/CheICalMCPTests/StaleSlotDocsTests.swift`
