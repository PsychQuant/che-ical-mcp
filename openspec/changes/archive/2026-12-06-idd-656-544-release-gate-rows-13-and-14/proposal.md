> Note (2026-12-09, #663): the second item of What Changes says that when the two `--cli` runs read differently, the run records both and reports to #591 without holding the tag. Row 14 as merged is narrower: a differing pair whose row 11 answer is `skipped` falls in class (2) and holds the tag, and #663 points that sentence to the closed list instead of giving it a verdict of its own. The text below is as archived.

> Note (2026-12-10, #663): after the maintainer's decisions of 2026-12-09 and 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7547232323, https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7571600431, https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7572297809 and https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7573194690), more cases hold the tag than the row 11 `skipped` named above: a row 10 `skipped` whose `id` is not the identifier the read-back's four other occurrences share (weeks two, three, four and six), any row 10 `skipped` when they share none, and a read-back that fails twice (its pass condition now also checks that the setup's edit of the first occurrence landed). Row 14 of the #544 release gate as merged with #663 gives the closed list. The text below is as archived.

## Why

PR #654 第三輪 verify 留下 #544 release gate 第 13、14 列的三處措辭缺口（#656）。第 13 列把 PR #582 之前的 `main`（`65722b27`）寫成一律回衝突，但那個版本只看比對到的事件有沒有自己的規則，兩條路的回應不同。第 14 列的 tag 規則沒有說第 11 列回 `skipped`（第三場還在，卻告訴呼叫者已經排除）怎麼處置，也把「第 10 列回沒有檢查，第 11 列也會」寫成必然，但兩列是各自重新讀 store 的 `--cli` process。

## What Changes

- 第 13 列結尾的括號改成依 `65722b27` 是否看到比對到的事件有自己的規則，分別寫出推得的回應（沒有：衝突；有：`skipped`），並說明在系列 id 被讀成第二場的那條路上，回 `skipped` 是 `main` 原本就有的缺陷，不是 PR #582 帶進來的；兩者都標成推得、沒有量過。回 `skipped` 就不打 tag 的規則不變。
- 第 14 列把「第 11 列也會回沒有檢查」改成條件句（兩次 `--cli` 讀到相同的比對結果與系列物件時），並寫出兩次讀得不一樣時要記什麼、回報到 #591、不擋 tag。
- 第 14 列的 tag 規則改成封閉清單，涵蓋第 10、11 列四次重試的每一種回應。
- `ExclusionRetryGateDocsTests` 改掉引用被換掉的句子的 pin，並為新句子加 pin，每一句在 rules 檔裡剛好出現一次。

## Non-Goals

- 在裝置上做第 13、14 列：需要裝置與行事曆授權，第 14 列還需要使用者在場。
- 改變重試的回應或寫入：`ExclusionRetryTarget` 與 `createEvent` 不動。
- 不寫 design：只改 release gate 的措辭與它的 docs pin。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: none（release gate 在 rules 檔裡，不在 specs）
- Affected code: `.claude/rules/mcp-binary-version-testing.md`（#544 一節的第 13、14 列）、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`
