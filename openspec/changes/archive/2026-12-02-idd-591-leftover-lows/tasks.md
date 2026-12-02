<!--
#591。測試先寫、看到紅再改；每個新 pin 一個 mutant，看到紅。沒有 [P]：一次只跑一個 build（共用的 build 鎖）。
-->

## 1. 規格與文件

- [x] 1.1 #581：`SeriesExceptionsSpecDocsTests` 的 scenario 參照檢查改成每個參照都要是現有標題；「Delete of one occurrence」的 THEN 寫出 record 要記得系列與時段（delta spec）。
- [x] 1.2 #583：docs/UNDO_HISTORY.md 補上提醒事項的 failed write；CHANGELOG #540 的兩句與 spec scenario 「Change-back through this server before the undo」加 pin，scenario 的兩個 stack 事實用獨立的 undo history 跑一次。
- [x] 1.3 #583：redo 拒絕文字把 `complete_reminder` 放進「問使用者」之下（整句測試、CHANGELOG）。
- [x] 1.4 #583：封存的 `idd-540-changed-after-source` tasks 1.1 加一行指向更正（archive-first unlock）。
- [x] 1.5 #587：README、README_zh-TW、CHANGELOG 的「at or east of UTC」改成以時段那天的時差判斷。
- [x] 1.6 #589：#573 release gate 第 3 步失敗的寫法改成第三次呼叫，並寫出第一次呼叫整個失敗的情形。

## 2. 測試

- [x] 2.1 #586：有結束日的規則在 20,000 上限的邊界測試；移除 `projectedSlots` 隱含的上限比較。
- [x] 2.2 #592：`NoUnrequestedAllCalendarQueryWiringTests` 補上 `predicateForReminders(in: .none / [] / in : nil)` 與預設 nil 的 `[EKCalendar]?` 參數。
- [x] 2.3 #603：實體標籤從各自函式的原始文字讀；所有啟動經 `LaunchedBinary`（Process、posix_spawn、debug binary 的位置、執行前檢查映像帶 deny 變數）；過時的註解。

## 3. 原始碼

- [x] 3.1 #582：移除 `ExclusionRetryTarget.resolve` 隱含的 `firstStart != nil`。
- [x] 3.2 #603：`CommitCount` 拿掉不需要的 Sendable 宣告；`undoSeriesUpdate` 的註解。

## 4. 證明

- [x] 4.1 完整 `swift test` 三個時區 0 failures；移除測試檢查（(檔案, 名稱)）；mutants。
- [-] 4.2 裝置格：不做。沒有改變任何寫入；#582 的兩項裝置量測留在 issue。
