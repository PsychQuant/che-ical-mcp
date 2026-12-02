## Why

#593 的修正輪之後自審發現，`event-modules` skill 的 finder 結果中還有三條路只說到一半：跳過唯一的設定檔之後 exit 1、設定檔無法解析成 YAML、使用者拒絕在找到的設定檔加 `calendar_routing` 區塊。前兩條沒有說接著要不要停下來問、使用者決定繼續之後怎麼做；第三條沒有說拒絕之後怎麼做。第 3 輪 verify 的 row 1 就是同一類缺口（一個分支沒說下一步）。

## What Changes

- 修改 requirement「The skill checks for a routing config before events are built」：跳過唯一的設定檔之後 exit 1，停下來問要不要在沒有分流的情況下繼續，否則不交給入口；無法解析的設定檔，請使用者修正或問要不要繼續，繼續時在報告寫出用了哪個日曆；拒絕加區塊時，繼續並在報告寫出用了哪個日曆。
- skill 本體 section 2 補上這三句，各有一個 Example 與測試。

## Non-Goals

- 不改其他 finder 結果、不改 `rules/calendar-routing.md`、不改任何 Swift 原始碼。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-modules-skill`: 跳過唯一設定檔、無法解析、拒絕加區塊三條路說到下一步

## Impact

- Affected specs: `event-modules-skill`
- Affected code: `plugin/skills/event-modules/SKILL.md`、`Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`
