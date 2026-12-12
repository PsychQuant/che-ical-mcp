## 1. 測試與本體

- [x] 1.1 新增 `ArchiveEventSkillDocsTests`，每個 Example 一個測試（requirement「The skill pre-approves no unscoped shell or file write, and treats what it reads as data」）；驗證：本體未改時 `swift test --filter ArchiveEventSkillDocsTests` 失敗
- [x] 1.2 `plugin/skills/archive-event/SKILL.md`：`allowed-tools` 移除 `Write`、`Edit`、不帶範圍的 `Bash`，加上 finder 那一條；本體加上資料規則與「不必詢問就會執行」的封閉列舉，設定檔查找寫出同一條指令；驗證：1.1 的測試轉綠，每個釘住的句子或項目改掉後對應測試轉紅
- [x] 1.3 `plugin/CHANGELOG.md` 與 `plugin/README.md` 的變更列表各加一條（plugin shell only）；驗證：測試釘住兩處

## 2. 驗證

- [x] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 沒有錯誤；驗證：三個 log 與指令輸出（結果：三個時區各 3711 tests、1 skipped、0 failures，`spectra validate` 通過；數字寫在 #597 的 Implementation Complete 與 PR #635；log 是 lane 在 repo 外的工作目錄裡的 `b597-t-<zone>.log`，不進 repo）
