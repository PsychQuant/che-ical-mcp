## Why

`create_calendar` 只能在預設帳號建行事曆或清單，沒有辦法指定帳號（#530）。

## What Changes

- `create_calendar` 多一個可省略的 `calendar_source`，值是 `list_calendars` 的 `source`。不給時照舊用預設帳號。
- 找不到那個帳號、或有兩個帳號同名時，寫入前就拒絕。
- 指定帳號時，只在那個帳號裡找同名的。
- 帳號不收新的行事曆或清單時（量過 Google：錯誤 17 與 24），訊息直接說明。

## Non-Goals

- 讓 Google 帳號可以從這裡建行事曆：EventKit 在存檔時就拒絕（#294）。
- 量 Exchange、其他 CalDAV 帳號收不收。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: `create_calendar` 指定帳號的規則

## Impact

- Affected specs: `calendar-resolution`
- Affected code: `Sources/CheICalMCP/EventKit/CalendarAccount.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/CalendarWriteSource.swift`、`Sources/CheICalMCP/Server.swift`、`mcpb/manifest.json`、`README.md`、`README_zh-TW.md`、`CHANGELOG.md`
