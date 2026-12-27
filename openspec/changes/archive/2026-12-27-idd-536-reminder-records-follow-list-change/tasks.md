## 1. 測試先寫

- [x] 1.1 requirement「Reminder records follow the identifier a list change gave」的三個 Example 各一個帶標記的測試，並釘住三個寫入點的呼叫與順序；驗證：`ReminderListChangeFollowTests`、`UndoKeepLaterEditsWiringTests`

## 2. 實作

- [x] 2.1 `CalendarUndoManager.followReminder`、`saveForHistory` 回傳存檔後的 ID、三個寫入點；驗證：1.1，並在 iCloud 與 Exchange 的拋棄式清單之間兩個方向各量一次
- [x] 2.2 changelog 與兩份 README；驗證：文件測試

## 3. 收尾

- [x] 3.1 相關測試與本機 CI 閘門；驗證：0 失敗
