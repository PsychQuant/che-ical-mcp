## 1. 測試與原始碼

- [ ] 1.1 `AllDayStoredDaysTests`：把 `testASecondsOnlyMidnightGapKeepsTheRawPair` 改寫成讀成那一天，並加兩天的配對、4 秒與 56 秒的缺口、前後兩天不變、00:00:00 起的一天在 00:00:12 起的配對不變、複製拒絕與只帶 `start_time` 的天數（requirement「An all-day event is read as the days it stands for」）；驗證：原始碼未改時 `swift test --filter AllDayStoredDaysTests` 失敗
- [ ] 1.2 `AllDayRange.storedDays` 的下限由 60 改成 1；驗證：1.1 轉綠，下限改回 60 時轉紅

## 2. 文字

- [ ] 2.1 `CHANGELOG.md` `[Unreleased]` 的 #546 條目改寫範圍並加 #572；規則檔加一節說明秒級缺口沒有在裝置上量過；驗證：讀過每一句與程式相符

## 3. 驗證

- [ ] 3.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 沒有錯誤；驗證：三個 log 與指令輸出
