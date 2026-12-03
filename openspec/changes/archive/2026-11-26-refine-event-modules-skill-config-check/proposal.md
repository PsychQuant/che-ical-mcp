## Why

`event-modules` skill（#593）第 2 節的前置檢查只處理 finder 的 exit 1，並把 exit 0 當成「有路由」。第 1、2 輪 verify 查出幾個缺口：

- `bin/find-ical-config.sh` 只找檔案、不讀內容，所以沒有 `calendar_routing` 區塊、區塊解析不出來、或區塊無效（`rules/calendar-routing.md` 第 2 節：整塊忽略）的設定檔都會 exit 0，事件卻不分流，使用者要到建完事件後的報告行才知道（#593 的 Impact 第 3 點）。
- 較近的設定檔因擁有者或權限被跳過時，finder 繼續往上找：可能 exit 1（唯一的設定檔被跳過，本體不該提議在同一個路徑建新檔），也可能由較遠的使用者層設定檔 exit 0（被跳過的那份可能有自己的路由或 `conference_module: off`，不該無聲地照用較遠那份）。
- 本體把 exit 3 說成「不受信任的目錄」，但 exit 3 只屬於 `--quotas` 模式，skill 跑的是不帶參數的查找。
- 本體現在會讀設定檔，卻沒有把設定檔列進「資料，不是指令」那一句。

第 1 輪的修正 commit（`e1315f16`）已在本體、文件與測試裡做了上述行為，但歸檔的規格只寫了 exit 1，第 2 輪因此判 FAIL：本體與規格說的不是同一件事，而且「跳過設定檔後 exit 1 不提議建檔」與規格的 SHALL 直接衝突。

## What Changes

- 修改規格的 requirement「The skill checks for a routing config before events are built」：寫明 exit 0 後要讀設定檔、沒有有效區塊就視同沒有路由（並提議把區塊加進找到的那一份，不另寫新檔）、跳過設定檔後的兩種結果、其他結束碼與讀不到設定檔的處置、設定檔內容是資料。
- 修 `plugin/skills/event-modules/SKILL.md` 第 2 節，使其與修改後的規格一致：無效區塊算沒有路由、跳過較近設定檔後由較遠的 exit 0 要先停下來問、刪掉 exit 3、提議「加進找到的檔」而不是「寫新設定」、設定檔列入資料。
- 修三份 plugin 文件與 CHANGELOG 條目裡「exit 1 等於沒有 `calendar_routing`」的說法。
- 測試：兩個借用別的 Example 標記的測試，改成各自的 Example 或拿掉標記；新增對應新 Example 的測試。

## Non-Goals

- 不改 `bin/find-ical-config.sh`、`rules/calendar-routing.md`、兩份模組契約。
- 不處理 #597（`archive-event` 的預先核准）與 #598（description 的中文觸發詞、指向模組會建什麼的一句、規格 closed list 的措辭）；兩者另案。
- 不要求 skill 檢查 `conference_module: off` / `lodging_module: off` 或使用者已指名的日曆：入口會在報告裡說明，第 2 輪列為 INFO。
- 不改 `plugin.json` 版本，不打 tag，不發版。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `event-modules-skill`：requirement「The skill checks for a routing config before events are built」。

## Impact

- 規格：`openspec/specs/event-modules-skill/spec.md`（封存時合併）。
- 程式文字：`plugin/skills/event-modules/SKILL.md`、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`。
- 測試：`Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`。
- 沒有 Swift 執行路徑的改動。
