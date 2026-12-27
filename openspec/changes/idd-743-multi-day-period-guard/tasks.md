## 1. Hook 與測試

- [x] 1.1 新增 `scripts/tests/multi-day-guard-test.sh`，requirement「A period of whole days in timed form is refused before the write」、「A long event with clock times passes when the same call is sent again」與「Other calls pass」的每個 Example 各一個帶標記的測試，另測 `hooks.json` 的註冊；驗證：hook 還不存在時測試失敗
- [x] 1.2 `plugin/hooks/multi_day_guard.py`、`plugin/hooks/multi-day-guard.sh` 與 `plugin/hooks/hooks.json` 的註冊，讓整天形狀的長事件每次都被拒絕、有時刻的長事件原樣重送才放行、其餘放行；驗證：1.1 的測試全過，以及對 hook 的判斷做突變時測試會失敗
- [x] 1.3 CI 在每個 PR 上跑新的測試（`.github/workflows/test.yml`）；驗證：workflow 的步驟內容審閱，步驟的指令在本機跑過

## 2. 規則與文件

- [x] 2.1 requirement「The skill says when an event is all-day」：`plugin/skills/calendar-management/SKILL.md` 與 `plugin/commands/quick-event.md` 寫明全天規則、被拒絕時怎麼做、整理既有事件的步驟；驗證：`scripts/tests/multi-day-guard-test.sh` 帶標記的測試釘住這幾段，拿掉任一段就失敗
- [x] 2.2 `plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md` 說明新的 hook；驗證：內容審閱

## 3. 驗證

- [ ] 3.1 完整 `swift test` 0 失敗，`scripts/tests/` 的 hook 測試全過，`spectra validate` 沒有錯誤；驗證：指令輸出
