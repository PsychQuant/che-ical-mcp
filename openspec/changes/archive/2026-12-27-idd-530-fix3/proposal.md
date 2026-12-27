## Why

#530 第 3 輪 verify：清單存檔報錯、又查得到它時，比的是清單物件自己的帳號，不是一開始選定的。

## What Changes

- 這條路也比一開始選定的帳號。
- 拿掉存檔之前多記的一次刷新；README 與 manifest 寫明什麼時候回「已建立」。

## Non-Goals

- 沒指定帳號時的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: `create_calendar` 指定帳號的規則

## Impact

- Affected specs: `calendar-resolution`
- Affected code: `Sources/CheICalMCP/EventKit/NewObjectSave.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`README.md`、`README_zh-TW.md`、`mcpb/manifest.json`
