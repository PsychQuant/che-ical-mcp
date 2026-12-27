## Problem

第 4 輪指出：#537 的例外說明漏了前提（原日曆的時段沒有被佔用才會寫回）；範例測試只比對片段，否認的回答也會通過。

## Root Cause

例外說明只寫了另一個日曆那一半。

## Proposed Solution

補上前提；測試比對整句。

## Non-Goals

- 程式不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the condition of the exception named in #537

## Impact

- Affected specs: `undo-history-discard`
