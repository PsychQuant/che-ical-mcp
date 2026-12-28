## Problem

第 3 輪驗證指出：存檔前就已經等於原值的交通時間，存檔後沒有再讀，就可能刪掉副本；還有別的欄位改變時，拒絕說「更新改了 travel_time」，其實沒有讀到；規格沒有寫明只看讀回的結果；標記的測試有一半的預期文字由產品自己產生。

## Root Cause

只登記有寫入的值；「更新改了什麼」用的是另一份清單。

## Proposed Solution

要還原的值不論有沒有寫入都在存檔後確認（原本沒有、之後也沒有的除外）；兩份清單都不列沒有讀到的交通時間；規格寫明以讀回的結果為準；測試改用獨立寫下的整段文字，並經過真的還原函式。

## Non-Goals

- 不把寫入呼叫自己的回答寫進 undo 的回答：存檔後讀得到原值時，它沒有意義。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-travel-time`: which travel times are read again, and what the refusal beside another change names

## Impact

- Affected specs: `event-travel-time`
- Affected code: `Sources/CheICalMCP/EventKit/TravelTimeRestoreLog.swift`、`Sources/CheICalMCP/EventKit/UndoGuardErrors.swift`、`Tests/CheICalMCPTests/TravelTimeRestoreTests.swift`
