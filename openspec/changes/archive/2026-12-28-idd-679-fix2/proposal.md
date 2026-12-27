## Problem

第 2 輪指出：變更說明與程式註解的摘要少了規格裡的前提；發版步驟 (c) 少了日期、基準讀取與 undo 之後的讀取；規格沒分開裝置量到的與記憶體裡跑的。

## Root Cause

第 1 輪只改了規格，沒有一起改摘要。

## Proposed Solution

摘要與註解寫出同樣的前提；步驟補上參數與兩次讀取；規格分開兩種證據。

## Non-Goals

(none)

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: what was measured and what was run in memory

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
