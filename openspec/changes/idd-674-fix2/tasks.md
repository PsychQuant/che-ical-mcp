## 1. 測試與本體

- [x] 1.1 requirement「The archived source is kept as a snapshot in the project folder」：`ArchiveEventSnapshotDocsTests` 改釘新句子、加「the body keeps every reading's raw source」；驗證：本體改寫前 10 個失敗
- [x] 1.2 `plugin/skills/archive-event/SKILL.md` 的〈Source snapshots〉與 Procedure；驗證：1.1 轉綠
- [x] 1.3 `ArchivedChangesDocsTests` 登記 `idd-674-fix2`，`supersededLater` 加上 `idd-674-fix1` 的這條 requirement

## 2. 驗證

- [ ] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 只剩「本 change 尚未封存」的失敗，`spectra validate` 沒有錯誤（封存後再跑那組測試，全部通過）
