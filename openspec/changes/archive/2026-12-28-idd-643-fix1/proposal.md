## Problem

第 1 輪指出：時限、快取、工具鏈輸出與找不到 bundle 的訊息有變，規格沒有寫；範例測試只比對文字行；新規格的 Purpose 待填。

## Root Cause

規格只寫了每個工作跑什麼。

## Proposed Solution

佛曆那一步的時限改回 15 分鐘，shell 工作不再印工具鏈版本；其餘寫進規格；測試逐步驟比對整段指令與時限。

## Non-Goals

- 改變每個工作測試的內容。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `ci-test-workflow`: the jobs, their limits and their cache

## Impact

- Affected specs: `ci-test-workflow`
- Affected code: `.github/workflows/test.yml`、`Tests/CheICalMCPTests/TestWorkflowJobsTests.swift`
