## Problem

第 1 輪指出：收尾查核只憑同名就刪日曆，會刪到別人建的；共同規則與 #537 專節在重建、再刪、計數上互相衝突；規格沒有寫 #544、#578 的讀取範圍與判定；測試只找片段，改成相反的意思也會過。

## Root Cause

規則替每一種殘留各寫一個處理方式，分支越多，沒寫到的情況與互相衝突的地方越多。

## Proposed Solution

收尾查核只數、不刪；只有 `create_calendar` 回 `created` 的 `id` 能刪，每個一次；建立時回別的就停下。#544、#578 的讀取範圍與判定寫進規格。測試逐字比對整段。

## Non-Goals

- 不改伺服器。

## Correction of an archived note

#669 的封存註記有兩處不準（#683 第 8 項），封存的檔案不改，在這裡更正：「five archived files of #658 carry one」只在指「帶有 #669 註記」時成立，帶有任何日期註記的有七份；第 1 輪取代的不只 stale-read 那一輪的句子，也取代了主要步驟的公開文字規則。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `device-check-calendars`: the closing count deletes nothing; the readings of a retry row

## Impact

- Affected specs: `device-check-calendars`
- Affected code: `.claude/rules/mcp-binary-version-testing.md`、`Tests/CheICalMCPTests/DeviceCheckCalendarsDocsTests.swift`、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`
