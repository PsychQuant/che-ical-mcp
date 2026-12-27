## Problem

第 1 輪指出：itinerary-check 的新行為、兩個報告項與截圖的例外沒有寫進正式規格；關掉快照後認不出留下的原文；總覽事件連續重建時會找不到原本的資料夾；manifest 寫到一半、路徑離開自己的資料夾、關掉原文時的 `.gitignore`、部分更正的標記都沒寫清楚；幾個 Example 與測試太寬或過時。

## Root Cause

上一個變更把行為寫進 skill，沒有同時寫進規格；重建的情況多記了一個會失效的狀態欄位。

## Proposed Solution

補規格；重建改以「manifest 指的事件已不在行事曆」判斷，不再多記欄位；其餘逐項寫清楚。

## Non-Goals

- 原子替換 manifest：skill 只有 Write 工具，做不到，寫成限制並說明讀到壞檔時怎麼辦。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the cases verify round 1 found
- `itinerary-calendar-check`: what the check reads of a source snapshot

## Impact

- Affected specs: `event-source-archiving`、`itinerary-calendar-check`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/skills/itinerary-check/SKILL.md`
