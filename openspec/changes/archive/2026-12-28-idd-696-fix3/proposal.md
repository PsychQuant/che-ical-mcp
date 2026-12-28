## Problem

第 3 輪指出：檔案在但執行不了會被當成沒有安裝，手動路徑的 `~` 在引號裡不展開，`--setup` 換一個 shell 時路徑可能不同；重試一次的規則還差兩處；幾處文字不準；標記的測試禁止了合法的 Markdown，卻漏掉引用裡的命令與另一張表格。

## Root Cause

診斷的每一步沒有寫明失敗時看什麼；測試用字串找段落，沒有先分清哪些行在程式碼區塊裡。

## Proposed Solution

先用 `ls` 看檔案在不在，再執行；`--setup` 用診斷印出的路徑；重試一次的說法在指南、規則與 skill 一致；測試先把文件分成正文與程式碼區塊再比對。

## Non-Goals

- 使用者把別的伺服器的路徑說成出問題的那一個時，文件無法查出來。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `grant-guidance-single-source`: when an installation is missing, and which call counts as the test

## Impact

- Affected specs: `grant-guidance-single-source`
- Affected code: `plugin/commands/check-tcc.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`plugin/rules/eventkit-error-debugging.md`、`mcpb/README.md`、`README.md`、`Tests/CheICalMCPTests/GrantTextsLeftDocsTests.swift`
