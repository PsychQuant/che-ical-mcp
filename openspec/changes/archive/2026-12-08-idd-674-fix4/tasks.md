## 1. 測試與本體

- [x] 1.1 requirement「The archived source is kept as a snapshot in the project folder」：`ArchiveEventSnapshotDocsTests` 改釘新句子，「the body leaves existing events' notes alone」改為「the source line names no snapshot」；驗證：本體改寫前 6 個失敗
- [x] 1.2 `plugin/skills/archive-event/SKILL.md`、`plugin/CHANGELOG.md`、`plugin/README.md`；驗證：1.1 轉綠
- [x] 1.3 `ArchivedChangesDocsTests` 登記 `idd-674-fix4`，`supersededLater` 加上 `idd-674-fix3` 的這條 requirement

## 2. 驗證

- [x] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 只剩「本 change 尚未封存」的失敗，`spectra validate` 沒有錯誤（封存後再跑那組測試，全部通過）
