## Problem

開場檢查用文字比對讀 `plugin.json`，寫法不同就讀出不同的版本。macOS 主版本只接受兩位數；有效的轉址有兩種寫法被拒絕；已經回答的伺服器也被強制結束。

## Root Cause

各處自己比對文字，條件寫得比需要的窄。

## Proposed Solution

用系統的 JSON 解析器讀版本，用同一個比較函式比 macOS 版本，接受所有轉址，只結束沒有如期回答的伺服器。

## Non-Goals

- wrapper 不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: The session check leaves installing to the wrapper

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `plugin/hooks/check-mcp.sh`、`scripts/tests/plugin-wrapper-test.sh`
