## Problem

undo 的說明文字有十四處不精確，來自 #660、#695、#536 最後一輪 review（#690、#700、#753）。

## Root Cause

說明在最後一輪之後才被指出，各自留成 issue。

## Proposed Solution

逐處改正；單獨修改過的場次得到「時段已被佔著」的回答時，不再說會是重複的事件。

## Non-Goals

- 改變哪些 undo 會寫入。
- 已發佈版本的 CHANGELOG。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the wordings of #660, #695 and #536

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/DeleteUndo.swift`、`Sources/CheICalMCP/Server.swift`、`mcpb/manifest.json`
