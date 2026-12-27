## 1. 測試

- [x] 1.1 requirement「How the hook reads a row」、「A long event with clock times passes when the same call is sent again」與「Other calls pass」的新 Example 各一個帶標記的測試；驗證：實作之前失敗
- [x] 1.2 requirement「The hook asks the server's binary」：不是拒絕的輸出不轉送；要求零輸出與結束碼 0 的 Example 都經真正的 hook 再驗一次，兩千列也走 hook；驗證：把 shell 或入口改壞時失敗

## 2. 實作與文件

- [x] 2.1 `MultiDayGuard.swift` 與 `multi-day-guard.sh` 照新的條件；驗證：1.1、1.2 全過，突變時測試會失敗
- [x] 2.2 README 與 changelog 寫明重送只適用於不是整天形狀的長事件，文件測試逐步核對整理步驟；驗證：拿掉任一步就失敗

## 3. 驗證

- [x] 3.1 完整 `swift test` 0 失敗；驗證：指令輸出
