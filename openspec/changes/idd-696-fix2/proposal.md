## Problem

第 2 輪指出：診斷用的檔案仍沒有綁定到出問題的伺服器（同一個用戶端可能有兩份，變數換一個 shell 就不見，手動路徑會被 shell 展開，版本檢查失敗被當成沒有安裝）；修好之後誰重試、重試幾次沒有寫清楚；幾處文字不準；標記的測試漏掉另一種圍欄寫法與同名標題。

## Root Cause

命令靠變數與一個版本檢查傳遞「是哪一份」，而規則與 skill 各自寫了重試。

## Proposed Solution

不用變數：每個命令寫出整條路徑，由診斷輸出的第一行確認身分。重試只有一次，規則與 skill 寫明是同一次；仍被拒就蒐集並回報，不重走步驟。

更正 `idd-696-fix1` 的提案第 9 列：接受的限制是只有 `~/.local` 為 symlink 的情況，不是整個家目錄。

## Non-Goals

- 文件測試比對指定的段落與所有命令；在段落外另加一節、用別的說法給出相反的指示，抓不到，這是文字測試的限制。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `grant-guidance-single-source`: the binary of the failing server by its whole path, and one retry

## Impact

- Affected specs: `grant-guidance-single-source`
- Affected code: `plugin/commands/check-tcc.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`plugin/rules/eventkit-error-debugging.md`、`mcpb/README.md`、`mcpb/PRIVACY.md`、`README.md`、`README_zh-TW.md`、`plugin/README.md`、`Tests/CheICalMCPTests/GrantTextsLeftDocsTests.swift`
