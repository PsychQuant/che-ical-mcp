## Why

#674 第 1 輪 verify（issue comment 7509758122）找到 2 項 Blocking 與 12 項 In-scope fix：快照只以來源識別對應，跨 thread 的改版、換網址、重用的訂房編號、改名的資料夾與沒有識別的來源都對應錯或對應不到；部分更正的比對會把沒點名的場次列成消失；會議事件的來源行路徑與 conference §6 衝突；`.gitignore` 與其他檔案的寫入順序、路徑限制只管 base、報告內容沒有寫進 requirement。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：資料夾跟著這次 run 解析出的事件、議程組或住宿走（manifest 記 `event_id`，每次讀取記 `source`），三步尋找；寫入順序（`.gitignore` 先寫並讀回）；部分更正的結構化檔；路徑限制涵蓋每個寫入路徑與 `snapshot` 指標；`raw/` 檔名由 skill 決定；來源行只在新建的事件上帶路徑，既有事件的 notes 不動；「不回填」的意思；報告的內容。
- `plugin/skills/archive-event/SKILL.md` 的〈Source snapshots〉、§3 來源行、Report、Procedure 指標照此改寫；`plugin/skills/event-modules/SKILL.md` 的 config key 舉例補上 `source_snapshots`。

## Non-Goals

- 不改 conference 與 lodging 契約；既有會議場次的來源行、住宿 notes 的快照指標、關閉 `raw/` 的開關、itinerary hook，追蹤於 #675。
- 不修改 #597 的 requirement（它的 trace 註解不在本 change 範圍）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 快照對應改以事件為準，並補寫入順序、部分更正、路徑限制與報告

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/skills/event-modules/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
