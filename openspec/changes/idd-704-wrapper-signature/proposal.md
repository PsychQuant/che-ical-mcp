## Problem

外掛的 wrapper 下載 binary 時只比對同一個 release 裡的 SHA-256。資產與 checksum 一起被換掉時，它看不出來（#704）。

## Root Cause

沒有檢查是誰簽的。

## Proposed Solution

下載完、執行與安裝之前，用 macOS 內建的 `codesign` 檢查每個架構都由專案的 Team ID 以 Developer ID 簽章。沒過就當成下載失敗。

## Non-Goals

- 檢查 Apple 公證（要連線，`--self-update` 會查）。
- 開場檢查 `check-mcp.sh` 自己的下載（#731）。

## Success Criteria

`bash scripts/tests/plugin-wrapper-test.sh` 與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: the signature a downloaded binary needs

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `plugin/bin/che-ical-mcp-wrapper.sh`、`scripts/tests/plugin-wrapper-test.sh`
