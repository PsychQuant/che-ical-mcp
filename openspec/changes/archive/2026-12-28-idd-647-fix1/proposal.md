## Problem

第 1 輪指出：移過下一場的首場若讀回帶重複規則就漏查；讀取失敗的錯誤在該列還沒輪到時就寫進紀錄；依日期找到的場次的檢查、讀取失敗的列、預演的假設與 span `all` 的文字改動，規格沒有寫；兩個範例測試用預設結果代替判定。

## Root Cause

規格只寫了帶 `/RID=`、沒有自己重複規則的列；檢查的錯誤在讀的時候就轉成文字並記錄。

## Proposed Solution

照 `delete_event` 的順序問兩個理由；讀取失敗留到輪到那一列才記錄；其餘寫進規格；範例測試走正式的判定。

## Non-Goals

- 讓日期範圍的預演知道其他理由的拒絕：它照舊把沒有拒絕的列當成會刪除，規格寫明。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `batch-following-delete-refusals`: which rows are checked and when, a check that fails, the dry run's assumption

## Impact

- Affected specs: `batch-following-delete-refusals`
- Affected code: `Sources/CheICalMCP/EventKit/FollowingDeleteRefusals.swift`、`FirstRemainingOccurrence.swift`、`EventKitManager.swift`、`EventBatchDeletionSource.swift`、`Server.swift`
