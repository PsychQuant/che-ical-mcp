## Problem

升級說明有三處不對：背景下載還沒完成或失敗時，下次啟動找不到新的 binary（#729）；`--help` 與 `plugin/CLAUDE.md` 仍說 wrapper 只在第一次安裝時下載（#730）；兩份 README 與伺服器在 Claude Desktop 權限被拒時的訊息，仍給一個已經不收錄這個 plugin 的 marketplace 的安裝指令（#732）。

## Root Cause

#483、#703 之後 wrapper 的行為變了，這些句子沒有跟著改。

## Proposed Solution

升級那一節只留使用者需要的步驟，其餘情況由 wrapper 自己的訊息說明；其他句子照現在的行為改寫；用測試固定。

## Non-Goals

- wrapper 的行為不變。
- 開場檢查 `check-mcp.sh` 的升級提示（#731）。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: what the texts say about upgrading

## Impact

- Affected specs: `self-hosted-plugin-marketplace`
- Affected code: `README.md`、`README_zh-TW.md`、`plugin/CLAUDE.md`、`Sources/CheICalMCP/Version.swift`、`Sources/CheICalMCP/EventKit/EventKitManager.swift`、`mcpb/README.md`
