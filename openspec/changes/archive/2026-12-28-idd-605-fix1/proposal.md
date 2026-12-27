## Problem

第 1 輪驗證：選日曆的參數型別不對、null、兩者都沒給時怎麼處理沒有寫進規格；路由沒有限定事件日曆，也沒說沒寫 source 時不比對帳號；標記的測試沒有走到查找。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

規格寫明各種參數的處理；路由只收事件日曆、只在規則有 source 時比對；測試的替身改跑同一支查找，拒絕從工具回覆檢查；delete_events_batch 的回覆重複呼叫給的名稱與 id。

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
- Affected code: `Sources/CheICalMCP/Server.swift`、`Tests/CheICalMCPTests/CalendarIDEveryToolHandlerTests.swift`、`plugin/rules/calendar-routing.md`
