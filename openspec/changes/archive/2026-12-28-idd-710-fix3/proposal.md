## Problem

第 3 輪指出：規格漏列一種 ID 的來源（整批刪除經系列第一場時，用伺服器找到的場次 ID）；刪除紀錄的接線測試只比對賦值的開頭；變更紀錄把舊版不拒絕的情況寫得太廣。

## Root Cause

規格是照單筆刪除寫的。

## Proposed Solution

規格補上第三種來源；測試比對到下一個賦值，並涵蓋兩種 span；變更紀錄寫明只限用 ID 直接找到的情況。

## Non-Goals

- 不改行為。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: which identifier is asked about

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `CHANGELOG.md`、`Tests/CheICalMCPTests/OneOccurrenceTestWiringTests.swift`
