## Problem

檢查 workflow 權限的測試抓不到幾種放寬方式：`write-all`、空的 key、加引號或冒號前有空白的 key（#728）；失敗訊息有一句不正確。

## Root Cause

測試想判斷哪些寫法安全，但它不是 YAML 解析器。

## Proposed Solution

不判斷：把每個 workflow 提到 `permissions` 的行原樣寫進測試，任何不同都要有人改那張表。

## Non-Goals

- 不改 workflow。
- 不解析 YAML。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

- `workflow-permissions`: how a change of what a workflow's token may do is noticed

### Modified Capabilities

(none)

## Impact

- Affected specs: `workflow-permissions`
- Affected code: `Tests/CheICalMCPTests/WorkflowPermissionsTests.swift`
