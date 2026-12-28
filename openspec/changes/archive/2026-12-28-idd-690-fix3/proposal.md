## Problem

第 3 輪指出：整批的測試沒有經過 `undo` 工具；規格誤稱 `delete_event` 不講整批復原；README 的條件少一項；CHANGELOG 把一條只限視窗外場次的規則寫成對所有紀錄都成立。

## Root Cause

測試直接呼叫內部函式；文字沒有寫出規則的對象。

## Proposed Solution

整批的測試經過伺服器自己的整批分支（工具最外層會先讀真的行事曆，測試不能經過）；規格寫明兩個說明各有哪些整批的句子；README 與 CHANGELOG 補上條件與對象。

## Non-Goals

- 文件測試比對提到 batch 或 member 的句子；用別的說法重述同一條規則的句子抓不到，這是文字測試的限制。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: what the two descriptions of one occurrence say of a batch

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `CHANGELOG.md`、`README.md`、`README_zh-TW.md`、`Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`、`Tests/CheICalMCPTests/StaleSlotDocsTests.swift`
