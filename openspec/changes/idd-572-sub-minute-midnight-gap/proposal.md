## Why

#572：`AllDayRange.storedDays` 只在午夜缺口為一分鐘到三小時時辨識 iCloud 的全天配對。某一天的第一個時刻在午夜之後幾秒（例如 America/Whitehorse 1900-08-20 的 00:00:12）時，缺口不到一分鐘，配對原樣回傳；date-only 的解析器卻已經把那一天讀成從 00:00:12 開始。於是這天寫入的一天全天事件，讀回時結束在下一天的 00:00:11，多算一天。

## What Changes

- `AllDayRange.storedDays` 的 iCloud 形狀下限由 60 秒改成 1 秒：第一個時刻在午夜之後 1 秒到三小時的那一天都辨識；第一個時刻就是 00:00:00 的一天照舊原樣回傳。
- 修改 requirement「An all-day event is read as the days it stands for」的範圍文字（一分鐘改成一秒），加一個秒級缺口的 Example。
- `CHANGELOG.md` `[Unreleased]` 的 #546 那一條同步改寫，加上 #572。
- 規則檔加一節：秒級缺口的儲存形狀是由一小時的量測推得，沒有在裝置上量過。

## Non-Goals

- 不動 Google 形狀（23:00 起、一小時缺口）。
- 不改三小時的上限（超過三小時的那幾天另見 #546 的 verify 紀錄）。
- 不改 `FlexibleDate`：它已經用那天的第一個時刻。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `all-day-skipped-midnight`: iCloud 形狀的缺口下限由一分鐘改為一秒

## Impact

- Affected specs: `all-day-skipped-midnight`
- Affected code: `Sources/CheICalMCP/EventKit/AllDayRange.swift`、`Tests/CheICalMCPTests/AllDayStoredDaysTests.swift`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
