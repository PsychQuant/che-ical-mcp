## 1. 測試

- [ ] 1.1 `scripts/tests/multi-day-guard-test.sh`：requirement「A period of whole days in timed form is refused before the write」、「A long event with clock times passes when the same call is sent again」、「Other calls pass」的每個新 Example 各一個帶標記的測試；日期比對建議的欄位，沒有輸出比對零位元組；驗證：在修正前的 commit 上失敗
- [ ] 1.2 `scripts/tests/multi-day-guard-random.py`：種子固定的 2,000 列批次，走 hook 的真正入口，檢查每一個被點名的列的日期性質；驗證：在修正前的 commit 上失敗，失敗時印出種子與那一列

## 2. Hook 與文件

- [ ] 2.1 `plugin/hooks/multi_day_guard.py` 與 `plugin/hooks/multi-day-guard.sh` 照新的條件拒絕、放行與記錄；驗證：1.1、1.2 全過，對判斷做突變時測試會失敗
- [ ] 2.2 requirement「The skill says when an event is all-day」：`/quick-event` 的單日預設還原，README 與 CLAUDE.md 說清楚由 Claude 重送、期限一天；驗證：文件測試逐項核對規則與每一個步驟，拿掉任一項就失敗

## 3. 驗證

- [ ] 3.1 完整 `swift test` 0 失敗，hook 的測試全過；驗證：指令輸出
