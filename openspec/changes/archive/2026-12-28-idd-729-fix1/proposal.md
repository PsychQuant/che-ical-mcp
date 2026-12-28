## Problem

第 1 輪驗證指出：說明少了幾個條件（背景下載裝好之後才找得到新版、已裝較新版時照常啟動、`--help` 會保留較新版、指南沒說會取代舊版）；標記的測試只比一部分，會放過相反的說法。

## Root Cause

段落縮短時省掉了條件；測試只比開頭或只找一種寫法。

## Proposed Solution

補上條件；測試比對整節、整行，並檢查舊 marketplace 的 plugin 名稱只出現在解除安裝的指令裡。

## Non-Goals

- wrapper 的行為不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: what the texts on upgrading say

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `README.md`、`README_zh-TW.md`、`plugin/CLAUDE.md`、`Sources/CheICalMCP/Version.swift`
