## Problem

第 3 輪指出：系列已不在、只剩一個單獨修改過的場次時，仍會列出它所在的日曆；#537 的一句話沒把「寫入的結果」與「回答」分開；範例測試沒檢查寫回的是原時間的一次性事件，也沒完全排除提示的字句。

## Root Cause

把 detached 當成「系列還在」。

## Proposed Solution

只有回報重複規則的事件才算系列；規格分開寫；測試補上。

## Non-Goals

- 系列第一場不見、識別碼讀到單獨修改過的場次時，不給提示（場次照樣寫回）。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: when the series counts as found

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`、`EventKitManager+SeriesExceptions.swift`
