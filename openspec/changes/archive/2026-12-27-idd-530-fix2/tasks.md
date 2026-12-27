## 1. 修正

- [x] 1.1 「哪些情況回已建立」與錯誤碼 1 都從工具的回覆測，沒有文字時失敗；`null` 被拒絕的測試；驗證：`CalendarWriteHandlerTests`
- [x] 1.2 確認移進 `createCalendar`，比選定的帳號，並在拋棄式日曆上用 `--cli` 再測一次；驗證：`CalendarUndoRecordWiringTests`、`NewObjectSaveTests`、`list_calendars` 讀回
