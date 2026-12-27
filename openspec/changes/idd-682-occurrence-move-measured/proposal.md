## Problem

沒有時區的計時系列裡，#426 的回答與 README 給「單獨搬走一個場次」這條路時沒有說沒量過，#532 的搬移列、更新的拒絕訊息與工具說明卻說沒有量過，兩邊不一致。

## Root Cause

那個搬移在這種系列上確實沒有量過，#652 與 #666 因此在一部分文字加了說明。

## Proposed Solution

在 iCloud 的拋棄式日曆上量過（2026-12-28）：四種場次都正確搬走。所以拿掉「沒有量過」的說明，文字就一致了。

## Non-Goals

- 改變會拒絕什麼、會搬什麼。
- 改寫已經發布的 CHANGELOG 條目。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: the texts of a timed series with no time zone

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`DetachedOccurrenceSpan.swift`、`Server.swift`
