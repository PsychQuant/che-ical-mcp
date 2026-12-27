## Problem

#674 的收尾清單：不能關掉快照或原文；改名讓 manifest 被拒時檔名對不上；幾種情況沒有寫（兩個資料夾同一個事件、umbrella 重建、截圖、網址裡的帳密、部分更正的標記）；itinerary-check 可能讀到原文。

## Root Cause

#674 只處理了主要流程，這些列在 #675。

## Proposed Solution

加兩個開關；列進 manifest 的檔不再改名，後來的讀取用自己的檔名；其餘情況寫明；itinerary-check 不讀 `raw/`。

## Non-Goals

- 讓 Stop hook 預設略過快照資料夾：`itinerary_ignore` 已能做到，hook 不改。
- 防止檢查之後、寫入之前路徑被換成符號連結，以及 `.gitignore` 的硬連結：skill 用 Write 工具寫檔，做不到，寫成限制。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the switches, the names of a snapshot's files, and the cases #674 left

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/skills/itinerary-check/SKILL.md`、`plugin/skills/event-modules/SKILL.md`、`plugin/rules/calendar-routing.md`
