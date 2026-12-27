## Problem

第 2 輪指出：佛曆工作可能跑到快取帶回來的舊測試 bundle；快取的退回順序、步驟名稱、時限與取消的說法不精確；測試漏看幾種改動。

## Root Cause

平行之後，佛曆工作的 bundle 不再一定是同一次建置的；規格沒有寫快取的退回順序。

## Proposed Solution

建置之前刪掉既有的測試 bundle；訊息寫出步驟名稱；規格補上其餘；測試核對 checkout、快取的路徑與鍵、filter 的整行。

## Non-Goals

- 用 YAML 解析器讀 workflow：測試逐行比對，規格寫明這個限制。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `ci-test-workflow`: the bundle of the Buddhist job, the cache, the limits

## Impact

- Affected specs: `ci-test-workflow`
- Affected code: `.github/workflows/test.yml`、`Tests/CheICalMCPTests/TestWorkflowJobsTests.swift`
