## Problem

第 3 輪指出：連同內容刪日曆會刪到別人放進去的事件，沒有寫明；T 被搬進別的日曆時，沒有要求先認出是這一輪的；一個都沒刪、或沒有取得清單時，查核沒有結果；規格少寫 #273 的例外與兩處公開回報；#532 有自己的一套查核；測試沒有檢查第 14 列的範圍。

## Root Cause

共同規則沒有寫到「沒有發生」與「沒有回應」的情況。

## Proposed Solution

各情況寫進同一條規則與規格。別人放進拋棄式日曆的事件會一起刪掉，寫成接受的代價，由維護者決定要不要改成先確認日曆是空的。

## Non-Goals

- 不改伺服器。
- 測試比對整個步驟與整段收尾；第 13、14 列只比對各自的句子，同一節末尾追加的句子不在比對範圍。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `device-check-calendars`: nothing deleted, no answer, and a series moved elsewhere

## Impact

- Affected specs: `device-check-calendars`
- Affected code: `.claude/rules/mcp-binary-version-testing.md`、`Tests/CheICalMCPTests/DeviceCheckCalendarsDocsTests.swift`、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`
