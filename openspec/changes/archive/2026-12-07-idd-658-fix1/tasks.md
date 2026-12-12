> Note (2026-12-07, #658): these entries describe the state before the later fix rounds of #658 and are not rewritten. Since then the canonical requirement is compared with the delta of the latest of #658's fix changes (this delta's requirement is recorded as superseded), the stale-read run of the #537 gate was rewritten again, and the freshness wording changed again.

> Note (2026-12-09, #669): task 1.3 also reworded in place a sentence of the first change's proposal (`idd-658-series-rename-guard-texts`, on what is compared with what); the third fix round (`idd-658-fix3`, its task 1.3) put that sentence back to its archived wording with a dated note.

## 1. Texts

- [x] 1.1 The requirement "The occurrence slot check follows a series this server renamed" (this change's delta) and the CHANGELOG #537 entry: the refresh is asked for by the read of the recorded calendar just before the check; the move-back item is the property of a series in A under a UID no rename noted in A, by any path, a UID-only change included, and "covered" only for a return under a new event identifier through a noting write. Verify: `SeriesRenameDocsTests` pins the new wording in the CHANGELOG and, after the archive, in the canonical spec; `ArchivedChangesDocsTests` compares the canonical requirement with this delta.
- [x] 1.2 [P] Comments of `seriesHoldsSlot`, `slotHolders` (with the listing range it uses), `restoreCalendar(for:kind:)` and `eventCalendarsForRestore`; the messages of `OccurrenceOriginWiringTests` and `SeriesRenameWiringTests` that state the freshness claim. Comments and messages only. Verify: every changed line under `Sources/` is a comment.
- [x] 1.3 [P] Archived #537 `tasks.md`: entry 1.5 wording, a dated note that 1.4 and 1.5 were corrected by #658, the round-label convention; the #658 proposal sentence on what is compared with what.
- [x] 1.4 The #537 gate: the refresh sentence and the stale-read run rewritten as its own run. Verify: `SeriesRenameDocsTests` pins the precondition, the stale result's combination and the "measures only the holder listing" sentence.

## 2. Tests

- [x] 2.1 `testARenameNotedAgainKeepsItsFirstPlace` asserts `maxRenames == 512`. Verify: red under `maxRenames = 256` (`("256") is not equal to ("512")`); green after the restore.
- [x] 2.2 `RecurrenceReadFormatTests`: a one-off event's output has no `is_recurring`, with and without `fields`. Verify: red when the formatter writes `is_recurring: false` for a one-off (both `XCTAssertNil failed: "false"`, with and without `fields`); green after the restore.
- [x] 2.3 Pins: the superseded #537 and #658 deltas by their own phrases; the negative pins scoped to the #537 entry and the rename requirement; `ArchivedChangesDocsTests` lists this change and records the requirement as superseded for #537 and #658, with its class doc naming the pair.

## 3. Checks

- [x] 3.1 `swift build --build-tests`; the touched classes and the docs tests reading a changed file; the full suite once at the final head, after the archive; removed-test check.
