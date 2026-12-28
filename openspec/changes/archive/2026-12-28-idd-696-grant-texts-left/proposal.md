## Problem

#672 把「macOS 檢查誰的存取權」集中到一份文件之後，仍有一些句子留在外面：SSH 的兩個方法、首次使用的說明、`.mcpb` 安裝指南、`/check-tcc` 與一條 plugin 規則（#696）。其中幾句沒有根據，或會讓人改錯地方。

## Root Cause

#672 的掃描只認得當時寫下的句型。

## Proposed Solution

只寫程式裡看得出來或量過的事；其餘寫明不知道，並指向那份文件。

## Non-Goals

- 量測 SSH 底下 macOS 會不會接受 CheICalMCP 自己的存取權（#382）。
- 改變 binary 印出的內容。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `grant-guidance-single-source`: documents promise no access that was not seen to work

## Impact

- Affected specs: `grant-guidance-single-source`
- Affected code: `README.md`、`README_zh-TW.md`、`mcpb/README.md`、`plugin/commands/check-tcc.md`、`plugin/rules/eventkit-error-debugging.md`
