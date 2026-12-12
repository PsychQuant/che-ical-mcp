## 1. 先寫會失敗的文件測試（RED）

- [x] 1.1 新增 `Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift` 並實作 Example「the description names a program and a stay booking」：驗證 SKILL.md 的 `description` 含 `program`、`議程`、`プログラム`、`スケジュール`、`booking confirmation`（對應 requirement「The plugin ships a trigger skill for the event modules」）；驗證：`swift test --filter EventModulesSkillDocsTests` 此時因為 skill 檔案不存在而失敗
- [x] 1.2 在同一個測試檔加 Example「the description marks the boundary with the neighbouring skills」：`description` 含 `quick-event`、`archive-event`、`itinerary-check`；驗證：同一指令此時失敗
- [x] 1.3 加 Example「the body links the index and both module contracts」：本體含 `rules/event-modules.md`、`rules/modules/conference.md`、`rules/modules/lodging.md`（對應 requirement「The skill points to the module contracts and restates none of them」）；驗證：此時失敗
- [x] 1.4 加 Example「the body carries no module marker line」：本體不含 `conference-module:`、`conference-module-item:`、`lodging-module:`；驗證：此時因檔案不存在而失敗
- [x] 1.5 加 Example「the body hands event creation to the existing entry points」：本體含 `archive-event`、`quick-event`、`calendar-management`，且不含 `create_event` 呼叫指示；驗證：此時失敗
- [x] 1.6 加 Example「the body runs the finder and states what exit 1 means」：本體含指令 `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh`、字樣 `exits 1` 與 `calendar_routing`（對應 requirement「The skill checks for a routing config before events are built」）；驗證：此時失敗
- [x] 1.7 加 Example「no write tool is pre-approved」：`allowed-tools` 不含寫入工具與裸 `Bash`，唯一的 `Bash` 是範圍收窄的 finder 指令（對應 requirement「The skill pre-approves read tools only」）；驗證：此時失敗
- [x] 1.8 加 Example「the plugin documents name the skill」：`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/rules/event-modules.md`、`plugin/CHANGELOG.md` 都含 `event-modules`，CHANGELOG 同一條含 `plugin shell only`（對應 requirement「The plugin documents list the skill」）；驗證：此時失敗。每個測試旁邊都用 `spec-example: event-modules-skill / <Example 標題>` 標記

## 2. 實作 skill（GREEN）

- [x] 2.1 新增 `plugin/skills/event-modules/SKILL.md` 的 frontmatter：`name: event-modules`、觸發語的 `description`（含分界句與「單一會議、單一開始時間不屬於本 skill」）、唯讀的 `allowed-tools`；驗證：任務 1.1、1.2、1.7 的測試轉綠
- [x] 2.2 寫 skill 本體章節「什麼輸入會到這裡」「前置檢查」「建立事件走哪個入口」：連到索引與兩份模組契約、只用一兩句話說各模組處理什麼、不出現標記行、指向 `archive-event`／`quick-event`／`calendar-management` 的建立流程；驗證：任務 1.3、1.4、1.5 的測試轉綠
- [x] 2.3 在本體「前置檢查」寫出 `find-ical-config.sh` 的指令與 exit 1 的處理（建立事件之前先告知並提議 `calendar_routing`，不靜默改用預設日曆）；驗證：任務 1.6 的測試轉綠

## 3. 文件

- [x] [P] 3.1 `plugin/CLAUDE.md` 的 Skills 小節補 `event-modules` 一條；驗證：任務 1.8 對該檔的斷言轉綠
- [x] [P] 3.2 `plugin/README.md` 的 Skills 表補一列、Changelog 區補一條並標 *plugin shell only*；驗證：任務 1.8 對該檔的斷言轉綠
- [x] [P] 3.3 `plugin/CHANGELOG.md` 補一條，說明新 skill、標 *plugin shell only*、不改版本號；驗證：任務 1.8 對該檔的斷言轉綠
- [x] [P] 3.4 `plugin/rules/event-modules.md` 補一句指向 `skills/event-modules/SKILL.md`，仿 `itinerary-check` 那一段，不重述模組；驗證：任務 1.8 對該檔的斷言轉綠

## 4. 驗證

- [x] 4.1 `swift test --filter EventModulesSkillDocsTests` 全部通過，並且 `swift build` 通過；驗證：兩個指令的結束碼都是 0
- [x] 4.2 `spectra validate add-event-modules-skill` 與 `spectra analyze add-event-modules-skill --json` 沒有 Critical 或 Warning；驗證：指令輸出
