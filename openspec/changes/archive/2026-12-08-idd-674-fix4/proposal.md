## Why

#674 第二次 `/idd-all` 第 2 輪 verify（issue comment 7515297732）留下 2 項 Blocking：快照只在行事曆有寫入時才建，與「再讀一次加一筆讀取」衝突，改版議程的變更被全部保留或拒絕時那一版不會留下；路徑在資料夾建立之前就寫進來源行，資料夾沒建成或被佔用時 notes 永久指錯。使用者把刪減的決定交給 Claude（issue comment 7519775678）。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：來源行不再帶快照路徑，從事件經 `state/archives.json` 的 `snapshot` 或來源行的識別（對得上 manifest 讀取的 `source`）找回資料夾；解析找到既有事件就留一筆讀取，不論有沒有寫入，`applied` 記錄寫入是否生效；只有沒找到也沒建立事件的 run 不留快照；舊結構化檔改名時，舊讀取的 `structured` 跟著改。
- `plugin/skills/archive-event/SKILL.md`、`plugin/CHANGELOG.md`、`plugin/README.md` 照此改寫。

## Non-Goals

- 其餘 verify 列（網頁來源的 state 鍵、路徑限制的方法、截圖、LOW 各列）與 #675 剩下的兩項（`raw/` 關閉開關、itinerary hook）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 來源行不帶快照路徑；找到既有事件就留讀取

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/CHANGELOG.md`、`plugin/README.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
