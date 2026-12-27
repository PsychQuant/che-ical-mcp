## 1. 測試

- [x] 1.1 requirement「How the hook reads a row」、「A period of whole days in timed form is refused before the write」與「A long event with clock times passes when the same call is sent again」改到的 Example 各一個帶標記的測試，含記錄被鎖住；驗證：實作之前失敗
- [x] 1.2 每一個要求零輸出與結束碼 0 的 Example 都經真正的 hook，逐一驗兩者；被截斷的拒絕不轉送；驗證：把 shell 改壞時失敗

## 2. 實作與文件

- [x] 2.1 `MultiDayGuard.swift` 換成四捨五入的規則，鎖不等待，`multi-day-guard.sh` 檢查頭尾；驗證：1.1、1.2 全過，突變時測試會失敗
- [x] 2.2 skill 與 README 的重送說明，文件測試釘住 skill 的建立範例；驗證：改反或拿掉就失敗

## 3. 驗證

- [x] 3.1 完整 `swift test` 0 失敗；驗證：指令輸出
