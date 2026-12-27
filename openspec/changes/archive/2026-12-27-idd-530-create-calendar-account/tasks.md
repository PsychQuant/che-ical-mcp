## 1. 測試先寫

- [x] 1.1 requirement「create_calendar can name the account」的三個 Example 各一個帶標記的測試；驗證：實作之前編譯不過或失敗
- [x] 1.2 `calendar_source` 傳到寫入端，省略與 null 都是不指定，錯的型別被拒絕；驗證：`CalendarWriteHandlerTests`

## 2. 實作

- [x] 2.1 `CalendarAccount`、`createCalendar` 的 `source` 參數、三個拒絕訊息；驗證：1.1、1.2 全過，並在拋棄式日曆上用 `--cli` 實測 iCloud 與不存在的帳號
- [x] 2.2 schema、manifest、兩份 README、changelog 與 release gate 的說明；驗證：`ManifestParityTests` 與文件測試

## 3. 收尾

- [x] 3.1 完整 `swift test` 0 失敗；驗證：本機 CI 閘門
