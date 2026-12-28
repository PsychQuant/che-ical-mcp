## Problem

第 1 輪指出：`/check-tcc` 與 skill 會對沒確認過的檔案執行診斷；外掛規則改了規格沒寫的重試與回報條件；幾處文字仍說得比證據多；標記的測試抓不到藏在註解或別處的文字；第 7 到 13 列的處置沒有寫進封存。

## Root Cause

命令從「取第一個」改成「列出全部」，沒有先問是哪一個。

## Proposed Solution

命令與 skill 先問是哪個用戶端，檔案回報自己是 `CheICalMCP` 才繼續；規則恢復重試與回報，回報前拿掉私人內容並讓使用者看過；文字與測試照寫。

issue 其餘各列的處置（理由見 #696 的 Diagnosis）：

| 列 | 處置 |
|---|---|
| 7 | #671 已做；binary 印出的其他字串在 #771 |
| 8 | 接受：S1 列讀成「看不出來」較保守，讀者照它蒐集資料，不會改錯設定 |
| 9 | 接受：限制在一種少見的安裝方式（經 symlink 的家目錄） |
| 10、11 | 接受：表格測試的範圍；缺的情境不會讓表格給出錯的動作 |
| 12 | 接受：掃描是提醒用的網，不是證明；重要的段落另有完整比對 |
| 13 | 接受：路徑寫在反引號裡，讀者仍找得到檔案 |

## Non-Goals

- binary 印出的文字（#771）。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `grant-guidance-single-source`: which binary the command and the skill run, and the plugin's rule

## Impact

- Affected specs: `grant-guidance-single-source`
- Affected code: `plugin/commands/check-tcc.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`plugin/rules/eventkit-error-debugging.md`、`mcpb/README.md`、`README.md`、`README_zh-TW.md`、`Tests/CheICalMCPTests/GrantTextsLeftDocsTests.swift`
