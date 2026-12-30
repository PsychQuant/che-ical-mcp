## Problem

第 1 到 3 輪每次都找到一處文字，重述了兩種形狀的結果，卻少了規格裡的某個前提，或把記憶體裡跑的 undo 寫成裝置量到的。

## Root Cause

同一組條件在規格、變更說明、程式註解與測試註解各寫一次，修一處就漏另一處。

## Proposed Solution

條件只留在規格。其他地方寫量到什麼、undo 在哪裡跑的，並指向規格；一個測試逐處檢查。發版步驟 (c) 另外比對 ID 與是否屬於系列。

## Non-Goals

(none)

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: what the places that tell the two shapes say

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`、`Tests/CheICalMCPTests/StaleSlotDocsTests.swift`、`Tests/CheICalMCPTests/StaleSlotLimitsTests.swift`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
