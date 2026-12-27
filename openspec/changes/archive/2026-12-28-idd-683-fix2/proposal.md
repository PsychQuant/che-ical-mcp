## Problem

第 2 輪指出：#537 自己的收尾步驟依標題刪事件，會刪到別人的，而且沒有回應時沒有處置；共同規則的查名擋掉了 #273 要驗的同名建立；#544 開頭與第 14 列衝突；規格少寫一分鐘的間隔與公開回報的欄位；測試抓不到追加的句子。

## Root Cause

#537 保留了自己的刪除步驟，與共同規則並存。

## Proposed Solution

#537 改用共同規則刪除，不再有自己的刪除步驟。查名的例外、一分鐘的間隔、公開回報的欄位寫進規則與規格。測試比對整個步驟，不只是其中的段落。

## Non-Goals

- 不改伺服器。
- 不改 #669 的封存註記（封存的檔案受保護；更正在 idd-683-fix1 的提案）。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `device-check-calendars`: one deletion rule for every section; when the count is taken; what is reported

## Impact

- Affected specs: `device-check-calendars`
- Affected code: `.claude/rules/mcp-binary-version-testing.md`、`Tests/CheICalMCPTests/DeviceCheckCalendarsDocsTests.swift`、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`、`Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`
