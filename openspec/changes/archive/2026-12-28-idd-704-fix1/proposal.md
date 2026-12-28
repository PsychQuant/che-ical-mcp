## Problem

第 1 輪指出：最新版本下載失敗時，和簽章無關的失敗也多印了 HTTP 狀態；標記的測試沒有用原樣的 wrapper，已安裝的檔案只比版本，沒有輸出的誤啟動看不出來。

## Root Cause

訊息直接接上共用的狀態變數；測試的替身放在 `PATH` 上，也就是要排除的那個位置。

## Proposed Solution

只有簽章沒通過時才在那兩行補上原因；測試加上原樣的 wrapper、逐位元組比對與啟動紀錄。兩份 README 的更新說明補上簽章檢查。

## Non-Goals

- 用真的簽過的檔案跑成功的案例：repo 裡沒有這種檔案，已用安裝好的正式版本手動確認。

## Success Criteria

wrapper 的測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: the messages of a failed download

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `README.md`、`README_zh-TW.md`、`plugin/bin/che-ical-mcp-wrapper.sh`、`scripts/tests/plugin-wrapper-test.sh`
