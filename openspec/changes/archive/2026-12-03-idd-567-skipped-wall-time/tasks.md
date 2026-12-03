## 1. 測試與實作

- [x] 1.1 `SkippedWallTimeTests`：從時區資料找出過去年份的跳過區間（一般 02:00、Havana 午夜、Lord Howe 30 分鐘、Apia 整天），區間內的 date-time 以新訊息拒絕、訊息含時區識別碼；區間前一秒與之後第一刻、秋季重複的那一小時讀出與修改前相同；不存在的日期與 `T24:00:00` 仍是 `invalidDate`；加 offset 的同一時刻可讀（requirement「A date-time inside a skipped interval is refused as not existing in its zone」）；驗證：實作前 `swift test --filter SkippedWallTimeTests` 失敗
- [x] 1.2 handler：`create_event` 帶 `timezone` 與跳過區間內的時間，回新訊息且沒有寫入；`OccurrenceDateInput.resolve` 的訊息寫出事件的時區；驗證：實作前失敗
- [x] 1.3 `FlexibleDate.parse` 第 2 步：時區 formatter 回 nil 後以 UTC 再讀，讀得到丟 `skippedWallTime`，否則 `invalidDate`；驗證：1.1、1.2 轉綠，每個 mutant 轉紅

## 2. 文件與驗證

- [x] 2.1 `CHANGELOG.md` `[Unreleased]` 一則；驗證：只寫量過的事（Foundation 探測與單元測試，沒有裝置）
- [x] 2.2 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 沒有錯誤；驗證：三個 log
