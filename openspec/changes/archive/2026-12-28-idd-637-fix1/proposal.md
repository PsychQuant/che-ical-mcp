## Problem

第 1 輪指出：解析器接受的鬆散寫法也會被拒絕，規格沒有寫；測試沒有在相鄰兩天測缺口之後的第一個時間。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

規格寫明所有讀得出時、分、秒的寫法都適用；測試補上相鄰兩天、兩個時區與鬆散寫法。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `skipped-wall-time`: A time alone that today's clock skips is refused as not existing

## Impact

- Affected specs: `skipped-wall-time`
- Affected code: `Tests/CheICalMCPTests/SkippedWallTimeTests.swift`
