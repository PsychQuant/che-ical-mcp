## Problem

第 2 輪指出：標記的測試仍有漏洞（預期結尾用產品的常數、CHANGELOG 只比片段、整批的測試沒有跑整批復原、manifest 沒有限定工具）；兩份 README 前面兩處仍用較寬的說法；規格一句「空出的時段什麼都不寫」說太多。

## Root Cause

同一個條件在一份文件裡寫了三次。

## Proposed Solution

README 前面兩處改為指向後面列出的完整條件；規格改成只說那一筆；測試比對整段，整批的測試跑真的成員。

## Non-Goals

- 不改行為。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: two clauses on an occurrence recorded outside the windows

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `README.md`、`README_zh-TW.md`、`Tests/CheICalMCPTests/StaleSlotDocsTests.swift`、`Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`
