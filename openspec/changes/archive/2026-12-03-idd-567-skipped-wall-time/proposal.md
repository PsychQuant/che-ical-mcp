## Why

#567：沒有 offset 的 date-time 若落在該時區撥快時鐘跳過的那段時間（`America/Havana` 的 `2028-03-12T00:30:00`、`America/Los_Angeles` 的 `2028-03-12T02:30:00`），`FlexibleDate.parse` 第 2 步的 formatter 回 nil，parser 丟出「is not a valid date … Supported formats」。值的格式是支援的、日期也存在，錯的是那個時刻在該時區不存在；目前的訊息把原因說錯了，呼叫端會去換格式，而不是換一個存在的時間或加上 offset。

## What Changes

- 第 2 步在該時區的 formatter 回 nil 之後，用同一個 factory 在 UTC 再讀一次；UTC 讀得到，就丟出新的拒絕訊息：寫出那個值、讀它所用的時區識別碼、說明那個時刻在該時區不存在（時鐘跳過它），以及可以怎麼改（換一個不在跳過區間內的時間，或加上明確的 offset）。UTC 也讀不到，照舊丟 `invalidDate`。
- 仍然拒絕，不把時間往後移（issue 的 Expected 未決，Choice Default Record 見 #567 的 Diagnosis）。

## Non-Goals

- 不改只有時間的值（第 4 步經 `Calendar.date(from:)` 會往後移，#637）。
- 不改只有日期、被當成時刻讀的值的訊息（`invalidDate` 的文字，#638）。
- 不改任何被接受的值讀出來的時刻，也不改 `invalidDate` 的文字。

## Capabilities

### New Capabilities

- `skipped-wall-time`: 落在時區跳過區間內的 date-time 以「該時刻在此時區不存在」拒絕

### Modified Capabilities

(none)

## Impact

- Affected specs: `skipped-wall-time`（新）
- Affected code: `Sources/CheICalMCP/FlexibleDate.swift`、`Tests/CheICalMCPTests/SkippedWallTimeTests.swift`（新）、`Tests/CheICalMCPTests/EventCreateHandlerTests.swift`、`Tests/CheICalMCPTests/OccurrenceDateInputTests.swift`、`CHANGELOG.md`
