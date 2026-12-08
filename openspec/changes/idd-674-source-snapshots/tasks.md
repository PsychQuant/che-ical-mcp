## 1. 測試與本體

- [x] 1.1 新增 `ArchiveEventSnapshotDocsTests`，requirement「The archived source is kept as a snapshot in the project folder」的每個 Example 一個測試（帶 `spec-example:` 標記）；驗證：本體未改時 `swift test --filter ArchiveEventSnapshotDocsTests` 失敗
- [x] 1.2 requirement「The skill pre-approves no unscoped shell or file write, and treats what it reads as data」：`ArchiveEventSkillDocsTests` 的「the body treats the source as data」改釘新的資料句（多了快照檔與 `source_snapshots`）；#597 requirement 在 canonical spec 的比對改為本 change 的 delta；`ArchivedChangesDocsTests` 登記本 change 與它修改的 #597 requirement；驗證：本體未改時資料句測試失敗
- [x] 1.3 `plugin/skills/archive-event/SKILL.md`：新增〈Source snapshots〉一節，資料句與「交給使用者權限設定」那句加上快照，`state/archives.json` 範例加 `snapshot`，§3 來源行加快照路徑；驗證：1.1、1.2 的測試轉綠
- [x] 1.4 `plugin/rules/event-modules.md` 與 `plugin/rules/calendar-routing.md` 各加一句指向 requirement（不重述）；驗證：1.1 的「only archive-event writes snapshots」測試
- [x] 1.5 `plugin/CHANGELOG.md` 與 `plugin/README.md` 的變更列表各加一條（plugin shell only）

## 2. 驗證

- [ ] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 沒有錯誤
