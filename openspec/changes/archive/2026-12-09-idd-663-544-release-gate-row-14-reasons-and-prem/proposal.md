> Note (2026-12-10, #663, decision (F), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7574910741): two rules written into this branch after verify rounds 5 and 6 were taken out of the change again: that every `create_calendar` of row 14 must answer `created` (with a `skipped` calendar neither used nor deleted), and the rewrite of the #544 section's closing check that followed from it. The closing sentence and row 14's calendar sentences are as they were before those rounds; keeping a run from using or deleting a calendar it did not create is tracked in #687. The text below is as archived.

> Note (2026-12-10, #663, decision (E), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7573194690): this note supersedes the pass condition given in the note below it (five occurrences and none in week five), which decision (E) changed later the same day. Besides five occurrences and none in week five the read-back now requires one occurrence in each of weeks one, two, three, four and six, the setup's `update_event` (span `this`, the first occurrence's `notes`) to have answered `updated`, and the read-back (`list_events` with `detail_level` `"standard"`) to show the edited `notes` on the occurrence of week one and on no other; a mismatch on any of these is redone once like a count mismatch, and a second one holds the tag. The identifier shapes stay out of the pass condition. The text below is as archived.

> Note (2026-12-10, #663): two claims written in the notes and text of #663 were replaced after this archive. The 「only two forms」 claim (that, by the code, a row 10 `skipped` with another `id` has only two forms) was not complete: a match that is another series' first occurrence edited in place answers with that series' identifier, so commit 0f25d98c gives the forms as examples. The reason that such an answer breaks #544's contract did not hold: none of the forms breaks what the #544 changelog entry promises. The maintainer's decisions of 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7571600431 and https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7572297809) give the ground now in the rules text: `skipped` is a success answer, and one whose `id` is not the identifier the read-back's four unedited occurrences share (or with any `id` when they share none) holds the tag, as before reported to #544 and #591. By the same decisions the identifier shapes left the read-back's pass condition, which is now five occurrences and none in week five; a different shape is recorded and rows 10 and 11 are run all the same. The text below is as archived.

> Note (2026-12-09, #663): the rules text merged with this change is wider and was re-decided. After the archive, the read-back failure was widened to any reading other than five occurrences without the fifth week, and verify round 1 led the maintainer to decide on 2026-12-09 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7547232323) that a row 10 `skipped` whose `id` is not the series' identifier holds the tag and is reported to #544 and #591 (it breaks #544's contract; it is not an answer #578 removed), and that a zone whose read-back fails is redone once on a new calendar, a second failure holding the tag. Change `idd-663-fix1` records that text. The text below is as archived.

## Why

#656 的 verify 留下 #544 release gate 第 11、13、14 列的九項 LOW／INFO 措辭缺口（#663）。第 14 列第四類只給一個理由（最多多回一次錯誤），卻列了兩個不是錯誤的成員：第 10 列指名別的識別碼的 `skipped`（成功的回應），以及第 10 列指名系列與第五場的衝突（代表建立形狀 D 時排除沒有落地，而沒有任何一步在建立之後讀回）。兩次讀取那一句在封閉清單之外自帶 tag 判定；同樣讀取的條件句少寫一個前提；第四類把在 +08:00 量過的 `main` 回應寫成只靠推得；第 11 列沒寫排除日的順序，而順序決定衝突指名哪一天。

## What Changes

- 第 14 列：第 10 列重試之前那次 `list_events`（帶 `calendar_name`）要讀到五個場次、沒有第五週的場次；讀到第五週的場次時，建立時的排除沒有落地，那個時區不做第 10、11 列，照第四類處理（維護者 2026-12-09 採用診斷的預設 (a)）。
- 第 14 列第四類改成「其他結果」，每個成員各自寫出理由：讀回讀到第五週的場次；第 10 列 `id` 不是系列識別碼的 `skipped`（#578 之前的回應，回報時只寫識別碼的形狀，另外回報到 #578）；其餘不寫入的錯誤（最多讓那個時區的重試多回一次錯誤）。三者都不擋 tag。
- 第 14 列：兩次讀取不一樣的那一句不再自帶 tag 判定，改指向下面的分類；同樣讀取的條件句把「第 10 列回沒有檢查」與「兩次讀到相同」寫在同一句。
- 第 14 列第四類的括號：`main` 在這個形狀回衝突，在 +08:00 量過（PR #582 的裝置表，第 10、11 列都回衝突），UTC 與 America/Los_Angeles 照 `65722b27` 的程式推得。
- 第 14 列「重複的查詢」改成「以標題與開始時間找重複事件的那次查詢」；第 13 列最後一句刪掉「因此」；第 11 列寫明排除日的順序（第五場在前）與理由（檢查照請求的順序、停在第一個還在的排除日）。
- 封存的 `idd-656-544-release-gate-rows-13-and-14` 的 `proposal.md` 與 `tasks.md` 頂端各加一行日期註記：第 14 列對第 11 列回 `skipped` 的兩次讀取仍擋 tag；下面的條目照封存時的原文，不改。
- `ExclusionRetryGateDocsTests` 改掉引用被換掉的句子的 pin，為新句子加 pin，為被換掉的片語加反向 pin；每一句在 rules 檔裡剛好出現一次。

## Non-Goals

- 在裝置上做第 13、14 列：需要裝置與行事曆授權，第 14 列還需要使用者在場。
- 改變重試的回應或寫入：`ExclusionRetryTarget` 與 `createEvent` 不動。
- 更正 #656 的 Implementation Complete 留言：那是 GitHub 留言，不是 repo 檔案。
- 不寫 design：只改 release gate 的措辭、它的 docs pin 與兩行封存註記。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: none（release gate 在 rules 檔裡，不在 specs）
- Affected code: `.claude/rules/mcp-binary-version-testing.md`（#544 一節的第 11、13、14 列）、`Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift`、`openspec/changes/archive/2026-12-06-idd-656-544-release-gate-rows-13-and-14/`（`proposal.md`、`tasks.md` 各一行註記）
