## Problem

開場檢查仍會採用兩秒之後才印出的版本、失敗的 macOS 版本查詢，以及不是轉址的回答。版本數字的位數上限與不讀 curl 設定檔，規格都沒寫。

## Root Cause

兩秒的時限只管直接啟動的程序，不管它留下的子程序。其他幾處只看了輸出、沒有看結果是否成功。

## Proposed Solution

由讀取的那一端計時，過了就不再等。查詢要成功而且是轉址才算。讀不到 macOS 版本時當成 14。版本數字用文字比較，沒有上限。規格改成逐項寫明。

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
