<!-- #591 的兩個維護者決定。測試先寫、看到紅再改。 -->

## 1. #588

- [x] 1.1 `CreateRetryIdentityTests` 與 `ExclusionRetryTargetTests` 釘住：時間系列的 00:00 第一場被單獨改成全天後，全天的重複請求在那個 00:00 回答那個系列（skipped），什麼都不寫；spec 寫明這是選定的行為。

## 2. #592

- [x] 2.1 handler 測試：同一標題在兩個日曆搜尋都失敗時，`similar_events_errors` 有兩筆 `{title, calendar, error}`；只有一筆失敗時一筆；沒有失敗時沒有這個欄位。看到紅。
- [x] 2.2 改成串列；工具說明寫出這個欄位；CHANGELOG 寫 BREAKING。

## 3. 證明

- [x] 3.1 完整 `swift test` 三個時區；移除測試檢查；mutants。
- [-] 3.2 裝置格：不做（回應形狀與純函式，handler 測試與純測試涵蓋）。
