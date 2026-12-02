<!-- PR #614 驗證第 2 輪（#591）。測試先改、看到紅。 -->

## 1. 去重

- [x] 1.1 handler 測試：同一日曆、兩列讀到的名稱不同（改名、沒有名稱）時只搜一次，錯誤帶第一列的名稱；fake 的名稱與請求的 `calendar_name` 不同。
- [x] 1.2 `SimilarSearch` 只用標題與日曆 identifier 比對。

## 2. #588 的敘述

- [x] 2.1 兩個測試加上 UTC 與洛杉磯主機；spec、CHANGELOG 與註解依主機時差寫出條件。

## 3. 證明

- [x] 3.1 完整 `swift test` 三個時區；移除測試檢查；mutants（先 commit）。
- [-] 3.2 裝置格：不做。
