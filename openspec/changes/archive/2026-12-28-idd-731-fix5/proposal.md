## Problem

伺服器自己結束時，它留下的程序沒有被結束。被截斷的第一行會被當成完整的版本。帶 `:443` 的 release 網址不算數。`plugin.json` 的位置是具名管道時，開場檢查會一直等。

## Root Cause

結束的清理只在逾時那一條路上做；取第一行時沒有看它是不是完整。

## Proposed Solution

兩條路都清理。第一行要完整、而且不超過 4096 位元組才算。只讀一般檔案。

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
