<!-- PR #614 驗證第 1 輪與維護者的新決定（#591）。測試先改、看到紅。 -->

## 1. similar_events_errors

- [x] 1.1 handler 測試：兩個帳號各一個同名日曆、同一標題都失敗時，兩筆 `{title, calendar, calendar_id, error}` 以 `calendar_id` 分開，`calendar` 是名稱；同一日曆另一個標題成功時只列失敗的那筆。
- [x] 1.2 名稱從存檔事件的日曆物件讀（`EventWriteValue.calendarTitle`），不多讀其他日曆；工具說明、CHANGELOG、spec 跟著改。

## 2. #588 的敘述

- [x] 2.1 兩個測試補上系列物件讀成全天第一場時的結果；文字把釘住歸給這兩個測試加上既有的 wiring pins，並寫明兩種讀法哪一種沒在裝置上量過；CHANGELOG 條目移到 Tests。
- [x] 2.2 `recurrence-excluded-dates` 寫明不比對種類。

## 3. 證明

- [x] 3.1 完整 `swift test` 三個時區；移除測試檢查；mutants（先 commit）。
- [-] 3.2 裝置格：不做。
