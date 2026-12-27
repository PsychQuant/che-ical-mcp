## Problem

#660 拒絕的旁邊有兩種形狀，照舊回答「已由系列還原」，兩種都沒有在裝置上量過（#679）。

## Root Cause

單獨刪除或單獨移動過的場次，在整個系列搬移之後怎麼樣，沒有量過。

## Proposed Solution

量完之後寫進規格、程式註解與發版檢查，並各加一個測試固定現在的回答。不增加拒絕。

## Non-Goals

- 第二種形狀不拒絕：紀錄分不出它與「場次真的回來了」，要拒絕就會連回答正確的情況一起拒絕。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the two measured shapes beside #660's refusal

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`（註解）、`Tests/CheICalMCPTests/StaleSlotLimitsTests.swift`、`.claude/rules/mcp-binary-version-testing.md`
