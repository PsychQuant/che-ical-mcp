## 1. 測試

- [x] 1.1 `Tests/CheICalMCPTests/MultiDayGuardTests.swift`：requirement「How the hook reads a row」、「A period of whole days in timed form is refused before the write」、「A long event with clock times passes when the same call is sent again」與「Other calls pass」的每個 Example 各一個帶標記的測試；驗證：實作之前失敗
- [x] 1.2 `Tests/CheICalMCPTests/MultiDayGuardBinaryTests.swift`：requirement「The hook asks the server's binary」的 Example，以及種子固定的 2,000 列批次，走 binary 的真正入口；驗證：實作之前失敗，失敗時印出種子與那一列

## 2. 實作與文件

- [x] 2.1 `CheICalMCP --check-event-input` 讀 hook 的輸入，該擋就印出拒絕，其餘不印，一律以 0 結束，不讀行事曆、不要求權限；驗證：1.1、1.2 全過，對判斷做突變時測試會失敗
- [x] 2.2 `plugin/hooks/multi-day-guard.sh` 改成呼叫那個 binary，任何失敗都放行；Python 的 hook 與測試刪掉；驗證：1.2 的 hook 測試，repo 裡不再有 `multi_day_guard.py`
- [x] 2.3 requirement「The skill says when an event is all-day」與各份說明文件照新的行為改；驗證：`MultiDayGuardDocsTests` 逐項核對，拿掉任一項就失敗

## 3. 驗證

- [x] 3.1 完整 `swift test` 0 失敗；驗證：指令輸出
