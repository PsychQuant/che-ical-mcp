## Problem

第 2 輪驗證指出：逐行找 `permissions` 仍是在猜 YAML，有誤擋也有漏掉；第二個測試綁住 `test.yml` 的 runner 寫法；失敗時印出整行原文；規格沒寫某個權限是否還需要由人判斷。

## Root Cause

沒有用真正的 YAML 解析器。

## Proposed Solution

用 macOS 內建的 ruby 解析 workflow，只比對整個 workflow 與每個 job 給了哪些權限。

## Non-Goals

- 不判斷某個權限是否還用得到。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `workflow-permissions`: the workflows are read by a YAML parser

## Impact

- Affected specs: `workflow-permissions`
- Affected code: `Tests/CheICalMCPTests/WorkflowPermissionsTests.swift`
