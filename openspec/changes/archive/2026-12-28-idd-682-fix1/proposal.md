## Problem

第 1 輪指出：兩個工具說明也改了，規格沒寫；多個場次的搬移列少了全文檢查；封存拿掉了檔案對照。

## Root Cause

規格只改了結果列與拒絕訊息。

## Proposed Solution

規格寫明兩個工具說明也不再說沒量過；`update_event` 只說有哪些路，不宣稱在哪裡跑過。測試放回全文，檔案對照放回去。

## Non-Goals

(none)

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: what the two descriptions say of the measured routes

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/Server.swift`、`Tests/CheICalMCPTests/ManifestParityTests.swift`、`Tests/CheICalMCPTests/EditedOccurrenceAddressTests.swift`
