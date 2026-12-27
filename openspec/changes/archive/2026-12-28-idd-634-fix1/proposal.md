## Problem

第 1 輪指出：收窄權限時，兩個 TCC 檔案的診斷流程也變了（診斷兩套安裝、多了從用戶端設定找執行檔的分支、先診斷才讀紀錄），規格沒有寫。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

兩個 TCC 檔案回到原本的流程，並把「收窄權限不改變流程」寫進規格；測試比對同一檔案的權限與正文。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `plugin-file-and-shell-grants`: No skill or command of the plugin pre-approves a file or shell tool without a scope
- `event-source-archiving`: The skill pre-approves no unscoped shell or file write, and treats what it reads as data

## Impact

- Affected specs: `plugin-file-and-shell-grants`, `event-source-archiving`
- Affected code: `plugin/commands/check-tcc.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`Tests/CheICalMCPTests/PluginFileAndShellGrantsDocsTests.swift`
