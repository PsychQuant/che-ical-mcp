## Why

#674 fix4 的 verify（issue comment 7536194053）沒有 Blocking，但有 8 項 In-scope fix：「找到既有事件就留讀取」沒有排除身分待回答與 `skipped` 交回別人事件的情況；沒有識別的來源與住宿變更通知無法從事件找回資料夾；開頭句仍說來源行指向快照；沒有 umbrella 的會議 run；從 manifest 讀到的路徑不受路徑限制；`applied`、待處理取消與 `.gitignore` 讀回的意思。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：身分待回答、會議沒有 umbrella 時不留快照；`skipped` 只在模組認定是這個來源的事件時才跟；從事件以 `event_id` 掃 manifest 找回資料夾；住宿 reading 的 `source` 用實際反映的那封信；路徑限制涵蓋 manifest 的路徑；`applied`、待處理取消、`.gitignore` 讀回的定義。
- `plugin/skills/archive-event/SKILL.md` 照此改寫。

## Non-Goals

- 網頁來源的 state 鍵、`raw/` 關閉開關、自動載入路徑、URL 的 userinfo（延後的項目）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 快照的條件與從事件找回資料夾的方式

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
