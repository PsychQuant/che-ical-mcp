## 1. 測試與本體

- [x] 1.1 `plugin/bin/tests/find-ical-config.test.sh` 加上不是一般檔案的 `config.yaml`、目標不存在或到不了的 symlink、進不去的 `.ical` 與 `.claude`（一般檔案、懸空 symlink、無搜尋權限）、使用者層候選檔與沒有候選檔時不出聲的案例；驗證：finder 未改時這些案例失敗
- [x] 1.2 `plugin/bin/find-ical-config.sh` 對這些候選檔印出警告；驗證：1.1 轉綠
- [x] 1.3 `EventModulesSkillDocsTests` 為四個新 Example 各加一個測試，並改資料規則那句的測試；驗證：本體未改時失敗
- [x] 1.4 `plugin/skills/event-modules/SKILL.md` 與 `plugin/rules/calendar-routing.md` 補上對應文字；驗證：1.3 轉綠

## 2. 驗證

- [ ] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 與 `spectra analyze` 沒有 Critical 或 Warning；驗證：三個 log 與指令輸出
