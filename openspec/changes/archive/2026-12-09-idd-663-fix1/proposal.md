> Note (2026-12-10, #663, decision (F), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7574910741): two rules written into this branch after verify rounds 5 and 6 were taken out of the change again: that every `create_calendar` of row 14 must answer `created` (with a `skipped` calendar neither used nor deleted), and the rewrite of the #544 section's closing check that followed from it. The closing sentence and row 14's calendar sentences are as they were before those rounds; keeping a run from using or deleting a calendar it did not create is tracked in #687. The text below is as archived.

> Note (2026-12-10, #663, decision (E), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7573194690): this note supersedes the pass condition given in the note below it (five occurrences and none in week five), which decision (E) changed later the same day. Besides five occurrences and none in week five the read-back now requires one occurrence in each of weeks one, two, three, four and six, the setup's `update_event` (span `this`, the first occurrence's `notes`) to have answered `updated`, and the read-back (`list_events` with `detail_level` `"standard"`) to show the edited `notes` on the occurrence of week one and on no other; a mismatch on any of these is redone once like a count mismatch, and a second one holds the tag. The identifier shapes stay out of the pass condition. The text below is as archived.

> Note (2026-12-10, #663): two claims written in the notes and text of #663 were replaced after this archive. The 「only two forms」 claim (that, by the code, a row 10 `skipped` with another `id` has only two forms) was not complete: a match that is another series' first occurrence edited in place answers with that series' identifier, so commit 0f25d98c gives the forms as examples. The reason that such an answer breaks #544's contract did not hold: none of the forms breaks what the #544 changelog entry promises. The maintainer's decisions of 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7571600431 and https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7572297809) give the ground now in the rules text: `skipped` is a success answer, and one whose `id` is not the identifier the read-back's four unedited occurrences share (or with any `id` when they share none) holds the tag, as before reported to #544 and #591. By the same decisions the identifier shapes left the read-back's pass condition, which is now five occurrences and none in week five; a different shape is recorded and rows 10 and 11 are run all the same. The text below is as archived.

> Note (2026-12-09, #663): the read-back paragraph merged after this archive also says where the first mismatch is recorded (with the zone's later result, in the report to #591), that the redo calendar's name still contains `#544`, and what a second mismatch records; and the section's "每個時區各用一個新的…拋棄式日曆" sentence notes the redo calendar. The text below is as archived.

## Why

#663 的 verify 第一輪（PASS 不成立，兩項 Blocking）指出第 14 列第四類的第二個成員歸因錯誤：第 10 列帶排除日，走 #544 的路，回系列的識別碼是 #544 的契約（CHANGELOG #544），#578 只改了沒有排除日的重試；以及讀回不符時那個時區不做重試、也不擋 tag，讀取範圍沒寫、要不要重做也沒寫。維護者 2026-12-09 重新決定：第 10 列 `id` 不是系列識別碼的 `skipped` 擋 tag；讀回不符時重做一次，再不符就擋 tag。

## What Changes

- 第 14 列第二類加入兩個成員：第 10 列回 `skipped` 而 `id` 不是系列的識別碼（違反 #544 的契約；這條路上只有兩種形式：比對到的事件讀得出自己的規則、不帶 `/RID=`、不是 detached，以它自己的識別碼回答；比對到的事件沒有識別碼，排除檢查整段略過，回 `unknown`），以及同一個時區的讀回兩次都不符；都擋 tag。第四類只剩其餘不寫入的錯誤。
- 第 14 列的讀回：寫明 `list_events` 的日曆與日期時間範圍（第一場前一週到第六場後一週的 00:00），通過條件是一個條件（五個場次、第五週沒有場次、第一場的 id 是 `<series id>/RID=…`、其餘四場的 id 是 `<series id>`）；不符時在新名稱的拋棄式日曆重做一次。
- 一節開頭與第 14 列設定句的「四次重試」改成「至多四次」；回報到公開 issue 時識別碼一律只寫形狀（`/RID=` 的數字與開始時間是量測值，照實寫）。
- 日期寫法的規則也涵蓋改第一場 `notes` 的 `update_event` 的 `occurrence_date`。
- 封存的 `idd-663-544-release-gate-row-14-reasons-and-prem` 的 `proposal.md` 與 `tasks.md` 頂端各加一行日期註記（只增不改）。
- `ExclusionRetryGateDocsTests` 為每一句改過的句子改 pin、加反向 pin。

## Non-Goals

- 第 13 列對不是重複事件的衝突與寫入沒有 tag 判定：那需要新的決定，另開 issue。
- 裝置上做第 13、14 列；改 `ExclusionRetryTarget` 或 `createEvent`。
- 更正 GitHub 留言（#656 的那句、#663 的 Implementation Complete）不屬於 repo 檔案。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: none（release gate 在 rules 檔裡，不在 specs）
- Affected code: `.claude/rules/mcp-binary-version-testing.md`（#544 一節的開頭與第 14 列）、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`、`openspec/changes/archive/2026-12-09-idd-663-544-release-gate-row-14-reasons-and-prem/`（`proposal.md`、`tasks.md` 各一行註記）
