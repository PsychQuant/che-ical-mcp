## Why

#674：`archive-event` 與它的兩個模組（會議、住宿）只留下兩樣持久的東西：`config.yaml` 與 `state/archives.json`（來源識別 → event id）。讀到的來源本身、從來源組裝出來的結構化資料，在規格裡沒有位置。來源是一封信時，事件備註的來源行還能指回信件；來源是網頁（議程只存在 inline script 裡）、PDF 或之後會改版的頁面時，來源行指不到任何留得住的東西，議程改版後也答不出「當初依據的是哪一版」。

## What Changes

- 新增 requirement「The archived source is kept as a snapshot in the project folder」到 `event-source-archiving`：`archive-event` 每次 archive（單一事件、會議模組、住宿模組）都在使用者的專案資料夾留一份來源快照 `<source_snapshots>/YYYY-MM-DD_<短名>/`，內含 `_manifest.json`、`raw/`（原文，`.gitignore` 擋掉）與建事件用的結構化檔；`state/archives.json` 的 entry 加 `snapshot` 指標；單一事件與會議事件的來源行結尾加上快照路徑。
- 修改 requirement「The skill pre-approves no unscoped shell or file write, and treats what it reads as data」：config 的封閉 key 清單加 `source_snapshots`；快照檔案列入「是資料」的清單；快照的寫入與 `state/archives.json` 一樣交給使用者自己的權限設定。`allowed-tools` 不變。
- `plugin/skills/archive-event/SKILL.md` 新增〈Source snapshots〉一節；`plugin/rules/event-modules.md` 與 `plugin/rules/calendar-routing.md` 各加一句指向它（模組契約本身不重述）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: archive 時在專案資料夾保留來源快照；skill 讀的 config key 與「是資料」的清單各多一項

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/rules/event-modules.md`、`plugin/rules/calendar-routing.md`、`plugin/CHANGELOG.md`、`plugin/README.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`（新檔）、`Tests/CheICalMCPTests/ArchiveEventSkillDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
- 不改 Swift 原始碼、`allowed-tools`、兩個模組契約（`conference.md`、`lodging.md`）與 itinerary hook。
