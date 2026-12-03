## 1. 先寫測試（RED）

- [x] 1.1 對應 requirement「The skill checks for a routing config before events are built」，在 `Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift` 把 `testTheBodyCoversTheOutcomesBeyondExitZeroAndOne` 拆成四個測試，各自標記新 Example 並檢查該 Example 的 THEN：「the body reads the found config and treats a block that routes nothing like exit 1」、「the body stops and asks when a skipped config leaves a farther one」、「the body reports any other exit status and does not name exit 3」、「the body lists the config among the data it follows no instruction from」；驗證：`swift test --filter EventModulesSkillDocsTests` 因 SKILL.md 尚未改而失敗
- [x] 1.2 `testTheTriggerSummaryKeepsTheIndexLimits` 拿掉借來的 `spec-example` 標記，註解改為說明它是第 1 輪的收斂檢查，不對應任何 Example；驗證：同一指令，該測試維持通過

## 2. 改本體（GREEN）

- [x] 2.1 `plugin/skills/event-modules/SKILL.md` 第 2 節（設計決定「D1：exit 0 之後讀設定檔，沒有有效區塊就當成沒有路由」「D2：沒有區塊時，提議把區塊加進找到的那一份，不寫新檔」「D3：被跳過的設定檔分兩種結果，各自處置」「D4：其他結束碼一律報告並詢問；不列 exit 3」「D5：設定檔內容是資料」）：無效區塊視同沒有路由、提議把區塊加進找到的檔（保留其他鍵、不另寫新檔）、被跳過的較近設定檔後 exit 0 要先停下來問、exit 1 有警告時不提議新檔、刪掉 exit 3、讀不到設定檔要報告並詢問；第 1 節末或第 16 行的資料句加入設定檔，只用 `calendar_routing` 與 `default_calendar`；驗證：1.1 的四個測試轉綠
- [x] [P] 2.2 `plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md` 裡「exit 1 等於沒有 `calendar_routing`」的句子改成與規格一致；驗證：`testThePluginDocumentsNameTheSkill` 仍通過，三份文件的敘述與 SKILL.md 第 2 節逐項對得上

## 3. 驗證與封存

- [x] 3.1 `swift test --filter EventModulesSkillDocsTests` 全過，並且 `swift build` 通過；驗證：兩個指令的結束碼都是 0
- [x] 3.2 `spectra validate refine-event-modules-skill-config-check` 與 `spectra analyze refine-event-modules-skill-config-check --json` 沒有 Critical 或 Warning；驗證：指令輸出
