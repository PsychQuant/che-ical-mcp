## Context

`plugin/rules/event-modules.md` 是模組的索引：它說每個會建立事件的入口（`archive-event`、`/quick-event`、`calendar-management` 的建立流程）讀到符合模組觸發條件的輸入，就照模組建，不在入口裡重述模組。這個設計讓規格只有一份，代價是模組只在入口已經被載入之後才會被讀到。入口的 `description` 沒有提到議程或住宿預訂，所以「這個會議的議程幫我加進行事曆」這種句子不一定載入哪一個入口，也不會讓使用者或模型知道有現成的模組。

這個 repo 加 skill 的既有做法（#327 `quota`、#341 `itinerary-check`）是：一個 openspec change、一個 `*DocsTests.swift` 文件測試、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`、`plugin/rules/event-modules.md` 各加一小段。本 change 照這個範圍做。

## Goals / Non-Goals

**Goals**

- skill 清單裡有一個 `description` 寫成觸發語的 skill，讓「議程」「program」「プログラム」「住宿預訂確認」這類語句載入它。
- 模組規格仍然只有一份：新 skill 指向 `rules/` 底下的契約，不複製。
- 使用者在沒有路由設定檔的資料夾要建議程時，事前就知道事件不會自動分流。

**Non-Goals**

- 不由新 skill 建立事件、不改模組、不新增 hook、不發版（見 proposal）。

## Decisions

**D1：一個 skill，名稱 `event-modules`。**
名稱對應 `rules/event-modules.md` 這個索引，日後新增模組只要擴充 `description` 與索引，不必再加 skill。
替代方案：`conference-program` 與 `lodging-stay` 兩個 skill。觸發語會更窄，但兩個模組共用同一個前置（先確認路由設定檔）與同一組邊界（對 `archive-event`、`quick-event`、`itinerary-check`），拆開會重複這兩段，並且多一個要維護的 `description`。取一個 skill。

**D2：本體只指路，不重抄規格。**
本體連到 `rules/event-modules.md`、`rules/modules/conference.md`、`rules/modules/lodging.md`、`rules/calendar-routing.md`，只用一兩句話說各模組處理什麼輸入，並且不出現模組的標記行（`conference-module:`、`conference-module-item:`、`lodging-module:`）。標記行定義去重與更新，是契約的一部分，複製進 skill 會在契約改了之後分岔。
替代方案：把觸發條件摘要進 skill。摘要與契約之間沒有機器可檢查的一致性，測試只能釘住「有連結」與「沒有標記行」，所以不摘要。

**D3：建立事件交給既有入口。**
skill 告訴模型：輸入帶來源（通知、公告、郵件串）時用 `archive-event`；使用者直接口述時用 `/quick-event`；一般日曆操作用 `calendar-management` 的建立流程。三者讀到模組觸發就照模組建，這是既有行為。
替代方案：新 skill 自己呼叫 `create_event`。這會讓模組有第四個入口，違反索引「入口指向模組、不重述模組」的原則，也要為它單獨定義授權。不採用。

**D4：路由設定檔的前置檢查。**
模組本身不選日曆，由 `calendar_routing` 決定（`rules/calendar-routing.md`）。skill 先跑 `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh`：exit 0 印出設定檔路徑，照常往下；exit 1 代表沒有設定檔，模組建出來的事件不會自動分到「會議」「旅遊」這類日曆，skill 在建立任何事件之前告訴使用者，並提議建立 `calendar_routing`，不靜默改用預設日曆。
替代方案：由模組契約自己檢查。契約刻意不選日曆，加進去會改變兩個既有 spec，超出本 change 的範圍。

**D5：工具授權最小化。**
`allowed-tools` 只列 `list_calendars`、`list_events`、`search_events`（兩種 MCP 前綴都列，與 `itinerary-check` 一致）與一條範圍收窄、引號包住根目錄的 `Bash`（`find-ical-config.sh`）。不列 `create_event`、`update_event`、`delete_event`、`Write`、`Edit`、未收窄的 `Bash`、`Read`。理由：被預先核准的工具在載入這個 skill 的那一輪就生效，而那一輪會讀進未受信任的議程與郵件文字。

**D6：測試是文件測試。**
和 `ItineraryCheckDocsTests` 一樣，用 XCTest 讀 repo 內的檔案（不呼叫行事曆、不需要 TCC 授權）。每個 spec Example 一個測試，測試旁邊用 `spec-example: <capability> / <Example 標題>` 標記，讓規格與測試可以互相對照。

## Implementation Contract

- **可觀察的行為**：載入 `event-modules` 的 session 會看到一份 `description` 含觸發語與分界的 skill；它的本體說明各模組處理什麼輸入、連到模組契約、先跑 `find-ical-config.sh`，找不到設定檔時在建立事件之前報告。
- **介面**：`plugin/skills/event-modules/SKILL.md` 的 frontmatter 有 `name: event-modules`、`description`、`allowed-tools`；本體章節順序為「什麼輸入會到這裡」「前置檢查」「建立事件走哪個入口」。
- **失敗情形**：`find-ical-config.sh` 找不到、或設定檔不可讀時，skill 報告並問使用者怎麼處理，不猜日曆。
- **驗收**：`swift test --filter EventModulesSkillDocsTests` 全部通過；`spectra validate add-event-modules-skill` 通過；PR 上 `swift build` 與 `swift test` 全綠。
- **範圍邊界**：在範圍內的是上述 skill、測試與五份文件的加法式小段；不在範圍內的是模組契約、`calendar-routing`、hook、版本號、`archive-event` 在 `CLAUDE.md` 的缺漏（#594）。

## Risks / Trade-offs

- [觸發語與 `calendar-management`、`archive-event`、`itinerary-check` 重疊，模型載入錯的那個] → `description` 寫明分界，測試釘住三個名稱出現在分界句裡。
- [觸發範圍過寬，每次「加行事曆」都載入它] → 觸發限定在「一份有至少兩個主辦方排定的有時間項目的議程」與「一則住宿預訂、改期、取消通知」，其餘走原本的入口。
- [本體與模組契約分岔] → 只連結不複製，測試檢查連結存在、標記行不存在。
- [`description` 只能提高載入機率，無法保證] → 這是已知限制，另由 `plugin/README.md` 的 Skills 表提供 session 之外的入口。
- [發佈面] → 預設 branch 同時是 marketplace 的來源，merge 之後下一次 marketplace 更新會帶出新 skill；版本號不動，已安裝的版本要等下一次發版。PR 內文照實寫。
