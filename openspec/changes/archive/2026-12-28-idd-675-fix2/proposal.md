## Problem

第 2 輪指出上一輪的修正還有缺口：行程檢查的讀取清單漏了辨識用的 `.gitignore`、沒有限制替代檔在同一個快照內且不在 `raw/`、沒說讀哪一個結構檔；manifest 被拒時沒說保留原本的指標；壞掉的 manifest 會跳過別的可用資料夾；三處規格與 skill 不一致；兩個測試仍比對片段。

## Root Cause

上一輪只改了 skill 或規格其中一邊，或只寫了一般情況。

## Proposed Solution

兩邊寫成同一條規則；測試比對整段文字。

## Non-Goals

(none)

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the cases verify round 2 found
- `itinerary-calendar-check`: which files the check reads of a snapshot

## Impact

- Affected specs: `event-source-archiving`、`itinerary-calendar-check`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/skills/itinerary-check/SKILL.md`
