## Why

#530 第 1 輪 verify：空字串會選中標題是空的帳號；`null` 的行為沒有寫進規格；存檔沒有報錯但帳號沒收下時仍回「已建立」；拒絕訊息說「什麼都沒建立」，清單清除失敗時不一定成立。

## What Changes

- 空字串一律拒絕；`null` 等同沒給。
- 指定帳號而存檔沒有報錯時，用新的 store 確認行事曆在那個帳號裡，看不到就不回「已建立」。
- 帳號拒收的訊息只說存檔被拒絕。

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
