## Problem

第 2 輪驗證：delete_events_batch 的回覆欄位與「名稱和 id 都沒給」的文字沒有寫進規格；id 參數的說明沒有寫何時必填；路由只帶 id 建立時不再核對名稱與帳號；幾個測試沒有檢查回覆。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

規格寫明這些；建立時一併帶規則的名稱與來源；測試補上回覆的檢查；路由的情境改為檢查規則檔寫了什麼。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: calendar_id selects one calendar

## Impact

- Affected specs: `calendar-resolution`
- Affected code: `Sources/CheICalMCP/Server.swift`、`Sources/CheICalMCP/EventKit/CalendarResolution.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Tests/CheICalMCPTests/CalendarIDEveryToolHandlerTests.swift`、`plugin/rules/calendar-routing.md`
