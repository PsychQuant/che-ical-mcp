## Why

#530 第 4 輪 verify：存檔已返回、之後在指定帳號看不到時沒有留刷新標記；規格有三處寫得比程式強或沒寫到；README 與 manifest 沒寫指定帳號的例外。

## What Changes

- 存檔返回之後一律留刷新標記，再決定回不回「已建立」。
- 規格寫明怎麼比帳號、讀不到帳號時的回答，以及已存下的不會移除。

## Non-Goals

- 自動移除存到別處的行事曆。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: `create_calendar` 指定帳號的規則

## Impact

- Affected specs: `calendar-resolution`
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift`、`Sources/CheICalMCP/EventKit/CalendarAccount.swift`、`README.md`、`README_zh-TW.md`、`mcpb/manifest.json`
