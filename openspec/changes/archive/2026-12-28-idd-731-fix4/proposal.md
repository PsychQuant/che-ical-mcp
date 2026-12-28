## Problem

開場檢查問完版本之後，規格說已回答的伺服器會自己結束、沒回答的會被結束，實際上兩種都不一定。`plutil` 除了 JSON 也接受屬性清單。帶查詢字串的 release 網址不算數。

## Root Cause

讀到第一行就不再看伺服器，之後的事沒有人管。

## Proposed Solution

規則改成一條：等伺服器結束，最多兩秒，到了就結束它與它同一組的程序。版本用嚴格的 JSON 解析器讀。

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
