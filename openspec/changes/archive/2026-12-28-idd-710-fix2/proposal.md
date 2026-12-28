## Problem

第 2 輪指出：第 1 輪補的規格說拒絕的回答會列出場次自己的 ID，實際只說「這是單一場次的 ID」並給出系列的 ID；三個標記的測試停在分類，沒有看產生的紀錄與回答的文字。

## Root Cause

規格是照分類的名稱寫的，沒有對照回答的文字。

## Proposed Solution

規格照實寫回答的內容；測試比對整段回答、產生的紀錄，以及共用判斷的整行。

## Non-Goals

- 不改回答的文字。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: what the refusal of a rule change says

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Tests/CheICalMCPTests/OneOccurrenceTestWiringTests.swift`
