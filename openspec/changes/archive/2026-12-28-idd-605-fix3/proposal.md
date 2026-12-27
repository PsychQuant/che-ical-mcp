## Problem

第 3 輪驗證：日期範圍刪除的兩個參數沒有寫何時必填；路由把所有建立錯誤都當成找不到日曆；批次列的錯誤文字與同名時的提示沒有寫進規格；幾個測試沒有檢查到。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

補上說明與規格，路由只把找不到與不符當成缺日曆，測試補齊每一列。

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
- Affected code: `Sources/CheICalMCP/Server.swift`、`Tests/CheICalMCPTests/CalendarIDEveryToolHandlerTests.swift`、`Tests/CheICalMCPTests/CalendarRoutingIDDocsTests.swift`、`plugin/rules/calendar-routing.md`
