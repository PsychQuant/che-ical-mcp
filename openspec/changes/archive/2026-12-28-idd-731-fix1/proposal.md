## Problem

開場檢查的查詢失敗或導向別處時仍會說有新的 plugin；伺服器的位置是資料夾時說成已安裝；讀不到 macOS 版本時當成 15；macOS 13 上仍會執行伺服器；環境設了 `SSLKEYLOGFILE` 時查詢會寫檔。五秒時限沒有寫進規格。

## Root Cause

各個條件分開判斷，查詢只看網址的尾端。

## Proposed Solution

查詢要成功、而且整個網址是這個專案的 release，才拿來比較。安裝與否只看一個條件。讀不到 macOS 版本就不查詢。規格寫明這些條件與時限。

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
