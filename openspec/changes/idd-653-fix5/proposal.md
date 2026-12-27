## Problem

第 5 輪指出：#537 的 Scenario 與兩份 README 也漏了「系列在原日曆佔著時段」的前提；範例測試仍能接受自相矛盾的回答。

## Root Cause

前提只補在例外說明；測試比對的是片段。

## Proposed Solution

補上前提；測試比對完整的回答。

## Non-Goals

- 程式不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the condition of #537's Scenario

## Impact

- Affected specs: `undo-history-discard`
