## Problem

第 3 輪指出：`/RID=` 只在外部識別碼的場次沒有檢查；span `all` 的共用拒絕文字也用在不是第一場的場次；工具說明、README 與提示沒跟上行為。

## Root Cause

篩選看的是呼叫者給的識別碼，不是找到的場次。

## Proposed Solution

每個識別碼都查，由找到的場次決定；規格、工具說明、README 與提示補上。

## Non-Goals

- 改變拒絕的兩個理由。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `batch-following-delete-refusals`: which identifiers are checked, and which refusal text names both calls

## Impact

- Affected specs: `batch-following-delete-refusals`
- Affected code: `Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift`、`FollowingDeleteRefusals.swift`、`EventBatchDeletionSource.swift`、`Server.swift`
