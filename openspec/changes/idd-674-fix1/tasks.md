## 1. 測試與本體

- [x] 1.1 requirement「The archived source is kept as a snapshot in the project folder」：`ArchiveEventSnapshotDocsTests` 的每個 Example 一個測試，改釘新句子並加新的 Example；驗證：本體改寫前的版本上失敗
- [x] 1.2 `plugin/skills/archive-event/SKILL.md` 的〈Source snapshots〉、§3、Report、Procedure 與 `plugin/skills/event-modules/SKILL.md` 的 key 舉例；驗證：1.1 的測試轉綠
- [x] 1.3 `ArchivedChangesDocsTests` 登記 `idd-674-fix1`，`supersededLater` 加上 `idd-674-source-snapshots` 的這條 requirement

## 2. 驗證

- [x] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 只剩「本 change 尚未封存」的失敗，`spectra validate` 沒有錯誤（封存後再跑那組測試，全部通過）
