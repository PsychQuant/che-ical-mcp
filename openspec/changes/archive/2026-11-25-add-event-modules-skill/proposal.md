## Why

會議議程模組（`plugin/rules/modules/conference.md`）與住宿模組（`plugin/rules/modules/lodging.md`）的規格放在 `rules/` 底下，只有進了 `archive-event`、`/quick-event`、`calendar-management` 的建立流程之後才會被讀到。五個既有 skill 的 `description` 都沒有「會議議程」「program」「プログラム」「住宿預訂確認」這類觸發語，所以使用者問「有沒有做議程的功能」時，模型只看得到 skill 清單與 `CLAUDE.md` 的概述，會回答沒有，並且手動逐筆建事件，不走模組（#593）。

## What Changes

- 新增一個 plugin skill `event-modules`：`description` 寫成觸發語，涵蓋會議／研討會／學會大會的議程與程式表、住宿預訂確認／改期／取消通知，並寫明與 `quick-event`、`archive-event`、`itinerary-check` 的分界。
- skill 本體只做指路與前置檢查：連到 `rules/event-modules.md` 與兩份模組契約，不重抄觸發條件、事件格式與標記行；建立事件的步驟留給既有的入口。
- 前置檢查：跑 `bin/find-ical-config.sh`，找不到設定檔（exit 1）時，先告訴使用者模組不會自動把事件分到「會議」「旅遊」這類日曆，並提議建立 `calendar_routing`，不靜默使用預設日曆。
- 工具授權只給唯讀的日曆工具與範圍收窄的一條 Bash，不預先核准建立、修改、刪除事件或寫檔。
- 文件：`plugin/CLAUDE.md` 的 Skills 小節、`plugin/README.md` 的 Skills 表與 Changelog、`plugin/CHANGELOG.md`、`plugin/rules/event-modules.md` 各補一小段。
- 新增文件測試 `Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`，釘住上述內容。

## Non-Goals

- 不由這個 skill 自己建立事件：建立仍走既有入口，各入口的授權與模組判斷不變。
- 不改兩個模組的觸發條件、事件格式、標記行與去重規則。
- 不新增模組，不新增 hook，不改 `calendar-routing` 的規則。
- 不改 `plugin.json` 的版本，不打 tag，不發版；已安裝的版本要等下一次發版才看得到新 skill。
- `plugin/CLAUDE.md` 的 Skills 清單漏了 `archive-event`，是另一個文件落差，記在 #594，不在這個 change 處理。

## Capabilities

### New Capabilities

- `event-modules-skill`: 一個以觸發語為 `description` 的 plugin skill，把會議議程與住宿預訂的輸入指向對應的模組契約，檢查路由設定檔，只預先核准唯讀工具。

### Modified Capabilities

(none)

## Impact

- Affected specs: 新增 `event-modules-skill`；`conference-module`、`lodging-module`、`calendar-routing` 的規格不變，新 skill 的內容與它們一致。
- Affected code: `plugin/skills/event-modules/SKILL.md`（新）、`Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`（新）、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`、`plugin/rules/event-modules.md`。
