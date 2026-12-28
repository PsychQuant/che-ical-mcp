## Problem

第 2 輪驗證指出：規格說搬移的回答以提醒看副本的那句結尾，實際上後面還有分鐘數；清除交通時間後事件重新整理失敗也不警示；標記的測試沒有比完整段回答。

## Root Cause

規格沒有對照最外層組出來的回答；「這台 Mac 讀不到欄位」的例外把重新整理失敗也算進去，而能記下原值的 Mac 一定讀得到這個欄位。

## Proposed Solution

規格寫明兩句的順序；拿掉例外，讀不到就說出來；測試比對最外層的整段回答。

## Non-Goals

- 不改回答的文字。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-travel-time`: a clearing that cannot be read is named, and the order of the two sentences

## Impact

- Affected specs: `event-travel-time`
- Affected code: `Sources/CheICalMCP/EventKit/TravelTimeRestoreLog.swift`、`Tests/CheICalMCPTests/TravelTimeRestoreTests.swift`
