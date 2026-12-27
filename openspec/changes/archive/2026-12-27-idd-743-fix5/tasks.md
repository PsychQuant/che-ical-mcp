## 1. 實作與測試

- [x] 1.1 requirement「The hook asks the server's binary」：shell 直接印出 binary 以 0 結束的輸出，目標不是一般檔案時放行；選項讀不到輸入時以 0 結束；驗證：FIFO 與目錄當輸入各一個測試，實作之前失敗
- [x] 1.2 requirement「A period of whole days in timed form is refused before the write」：兩個情境改字；驗證：跨夏令時間的例子與檀香山的例子各一個測試，釘住規則的行為
- [x] 1.3 放行範例的標記移到驗零輸出與結束碼 0 的測試，鎖的測試有時限；驗證：`spec-change.py links` 沒有缺
- [x] 1.4 README 寫明重送以拒絕理由為準；驗證：文件測試

## 2. 驗證

- [x] 2.1 完整 `swift test` 0 失敗；驗證：本機 CI 閘門在最終 commit 上的紀錄
