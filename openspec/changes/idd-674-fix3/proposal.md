## Why

#674 第二次 `/idd-all` 的第 1 輪 verify（issue comment 7511384081）留下 2 項 Blocking：快照資料夾在行事曆寫入前就建立，寫入回 `skipped`、失敗或被拒時留下只有 `.gitignore` 的孤兒資料夾；結構化檔改成行事曆讀回之後，issue 要的「當時組裝的那份議程」沒地方放，比對比的是行事曆變化而不是來源變化。使用者同意把設計收窄、修最後一輪。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：解析時只算出路徑；至少一筆行事曆寫入生效之後才建立資料夾與檔案（`.gitignore` → 舊結構化檔保留 → 新結構化檔與 `raw/` → manifest 最後）；沒有寫入生效時不建資料夾；`skipped` 後寫入既有事件時跟著那個事件；取消只在刪除生效時加讀取；結構化檔是從來源組裝的那份，部分更正沒有上一版時標 `partial`；`raw/<n>` 的 n 是讀取序號；既有 `.gitignore` 不覆寫。
- `plugin/skills/archive-event/SKILL.md` 照此改寫。

## Non-Goals

- 網頁來源的 state 鍵、路徑限制的方法與自動載入路徑、截圖、conference §6 重寫已帶路徑的場次、LOW 各列不在本輪。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 快照在行事曆寫入之後建立；結構化檔回到組裝的那份

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
