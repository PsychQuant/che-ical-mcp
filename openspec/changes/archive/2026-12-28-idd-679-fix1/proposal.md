## Problem

第 1 輪指出：規格沒寫工具說明也要改；兩種形狀的規則各少一個前提；發版檢查沒有寫限定日曆的讀取，也沒有把量過與沒量過的分開；封存拿掉了檔案對照。

## Root Cause

補寫兩種形狀時只寫了量到的情況。

## Proposed Solution

補上前提、步驟與工具說明的要求；檔案對照放回去。

## Non-Goals

(none)

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the conditions of the two shapes, and the texts that name the measurement

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `.claude/rules/mcp-binary-version-testing.md`、`CHANGELOG.md`
