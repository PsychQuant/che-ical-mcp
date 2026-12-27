## Problem

發版檢查各節用名稱建立拋棄式日曆、結束時刪掉並數名稱，但沒有寫同名的日曆已經在、或數到不是這次建立的日曆時怎麼辦（#687）；#537 一節的收尾與 #544 一節第 13、14 列有幾步沒寫到前一步的每一種結果（#683、#688）。

## Root Cause

每一節各寫各的收尾句，沒有共同的規則。

## Proposed Solution

在第一節發版檢查之前寫一條共同的規則，各節照它做；改正 #537 與 #544 兩節的那幾步。

## Non-Goals

- 不逐節改寫收尾句：規則寫明以它為準。
- 封存的紀錄（#683 第 8 項、#688 第 5 項）不改。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

- `device-check-calendars`: which calendars and lists a release-gate run may write into and delete

### Modified Capabilities

(none)

## Impact

- Affected specs: `device-check-calendars`
- Affected code: `.claude/rules/mcp-binary-version-testing.md`、`Tests/CheICalMCPTests/`
