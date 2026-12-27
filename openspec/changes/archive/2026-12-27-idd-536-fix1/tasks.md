## 1. 修正

- [x] 1.1 一次 history 呼叫、空的 ID、改寫的範例，各有測試；驗證：`ReminderListChangeFollowTests`
- [x] 1.2 補量「先丟掉搬移的紀錄再 undo」兩個方向；驗證：建立的 undo 找得到那筆提醒事項，因為清單改過而拒絕，不再回找不到
