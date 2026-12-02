## Why

`event-modules` skill 的設定檔檢查在 #593 第 3 輪 verify 仍有缺口：較近的設定檔被跳過、較遠的設定檔 exit 0 時，本體只說停下來問，使用者同意之後沒有說要讀並檢查那一份；無法解析的 YAML 被當成「沒有區塊」而提議加區塊；exit 1 的提議沒有排除跳過警告的情況；設定檔的資料規則不在共用的資料句。同一個 skill 的 #598 也還缺中文觸發詞（會議、研討會、學會大會、把議程加進行事曆）、一句「模組建出什麼由契約定義」，以及規格把觸發詞寫成 closed list 的措辭。

## What Changes

- 修改 requirement「The skill checks for a routing config before events are built」：把 finder 的每種結果寫成互斥的情況（exit 0 無警告、exit 0 有跳過警告、exit 1 無警告、exit 1 有跳過警告、其他 exit status），並把「讀到一份要用的設定檔之後怎麼做」寫成一組共用規則（有效區塊、沒有或無效區塊、無法解析的 YAML、讀不到），跳過警告之後使用者同意用較遠的檔，也走同一組規則；跳過警告後 exit 1 不提議任何新設定檔；設定檔列入共用的資料句。
- Scenario「No config applies」限定 finder 沒有跳過任何設定檔；新增或改寫的 Example 各自有測試，Example 標題「treats a block that routes nothing like exit 1」改成說它真正做的事。
- 修改 requirement「The plugin ships a trigger skill for the event modules」：觸發詞改成「至少包含」，並加入 `會議`、`研討會`、`學會大會`、`把議程加進行事曆`（#598）。
- skill 本體加一句：模組建出哪些事件（總覽事件、每個項目一個事件、平行場次合併、預設提醒）由模組契約定義，回答「會建哪些事件」要讀契約（#598）。
- `plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md` 的 `event-modules` 條目改成不逐項重述 finder 結果，只說檢查什麼、指向本體，並寫「ownership or permissions」。

## Non-Goals

- 不改 `archive-event` 的 `allowed-tools` 或本體（#597，需要先確認它實際用到的指令與路徑，不是小幅文字修改）。
- 不改 `bin/find-ical-config.sh`、`rules/calendar-routing.md` 或任何 Swift 原始碼。
- 不改版本號、不打 tag、不發版。
- 不改已封存的 change 目錄；它們是當時的紀錄，這個 delta 是新的紀錄。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-modules-skill`: 設定檔檢查涵蓋 finder 的每種結果（#593 第 3 輪），觸發詞改為「至少包含」並加入中文觸發詞（#598）

## Impact

- Affected specs: `event-modules-skill`
- Affected code: `plugin/skills/event-modules/SKILL.md`、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`、`Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`
