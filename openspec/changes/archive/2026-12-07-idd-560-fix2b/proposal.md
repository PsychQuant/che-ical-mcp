## Problem

`idd-560-fix2` 在 requirement「Stale and busy protection」的 #285「不符」Scenario 加上 #560 的情形，但這條 requirement 沒有任何 Example，`spec-change.py links` 因此回報缺少檢查。

## Root Cause

修改的 requirement 沒有可執行的 Example。

## Proposed Solution

在 #285 的 Scenario 下加一個 Example，由既有的 restorer 測試演練。

## Non-Goals

- 改變任何行為。

## Success Criteria

- `spec-change.py links` 回 ok。

## Impact

- Affected specs: `undo-history-discard`（Stale and busy protection）
- Tests: `SeriesExceptionsRestorerTests`（標記）
