## Why

#530 第 2 輪 verify：存檔後的確認沒有拿一開始選定的帳號比；已確認存好的清單會被第二次讀回推翻；沒回「已建立」時仍留 undo 紀錄，規格沒寫；`null` 會退回預設帳號。

## What Changes

- 確認移進存檔流程，只在存檔沒有報錯時做，比的是選定的帳號。
- 沒回「已建立」就不留 undo 紀錄。
- `calendar_source` 是 `null` 時拒絕。

## Non-Goals

- 沒指定帳號時的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: `create_calendar` 指定帳號的規則

## Impact

- Affected specs: `calendar-resolution`
- Affected code: `Sources/CheICalMCP/EventKit/CalendarAccount.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/CalendarWriteSource.swift`、`Sources/CheICalMCP/Server.swift`
