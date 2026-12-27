## Problem

第 3 輪指出：行程檢查仍可能經由符號連結讀到原文、把沒有登錄的新原文算成已讀，同一筆讀取有多個結構檔時沒有規則；重建 umbrella 時不會用被取代的事件 id 搜尋；分配名稱時只看磁碟；幾個情境與測試的範圍不對。

## Root Cause

規則只寫了 manifest 由 skill 正常寫成時的情況，沒有寫被改過、寫到一半或搬過位置時怎麼辦。

## Proposed Solution

每一種情況都寫明結果：不能確定時不讀、不算已讀，並在報告說明。測試比對整段文字與整節裡提到搬移的句子。

## Non-Goals

- 搬移過、而且 manifest 寫入又被拒的資料夾：不會再找到，報告會說明。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the cases verify round 3 found
- `itinerary-calendar-check`: when a raw file counts as read

## Impact

- Affected specs: `event-source-archiving`、`itinerary-calendar-check`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`plugin/skills/itinerary-check/SKILL.md`
