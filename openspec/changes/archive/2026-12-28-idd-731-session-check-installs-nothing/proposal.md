## Problem

SessionStart hook `check-mcp.sh` 的安裝與升級跟 wrapper 不一致：拿最新 release 當標準、建議用 curl 升級、缺 binary 時不核對 SHA-256 就安裝，還可能多註冊一次 server。

## Root Cause

這支 hook 寫在 wrapper 會釘住版本、核對 checksum 之前。

## Proposed Solution

hook 只說明現況：裝了哪一版、有沒有新的 plugin、工具不見時怎麼再試。不預告 wrapper 會做什麼，不安裝、不註冊、不印下載網址。

## Non-Goals

- 重複註冊的檢查（#717，PR #724）。

## Success Criteria

`bash scripts/tests/plugin-wrapper-test.sh` 與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: what the check at session start does

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `plugin/hooks/check-mcp.sh`、`scripts/tests/plugin-wrapper-test.sh`
