> Note (2026-12-07, #658): these entries describe the state of 2026-12-06, before the fix rounds; they are not rewritten. This issue's fix changes (`idd-658-fix1` onward, archived next to this change) replaced what entries 1.1, 1.2, 2.2, 3.1 and 3.2 describe: the requirement is now compared with the delta of the latest of #658's fix changes, the stale-read run of the #537 gate is a run of its own in calendars GC and GD, and #537 entry 1.4 was worded again (it keeps its first wording in brackets).

## 1. Texts

- [x] 1.1 The not-covered clause of the requirement "The occurrence slot check follows a series this server renamed" (this change's delta) and the CHANGELOG #537 entry: the undo's move back kept the series' new identifiers; a move back that gives new identifiers notes a rename in A and is covered. Verify: `SeriesRenameDocsTests` pins the new wording in the CHANGELOG and, after the archive, in the canonical spec; `ArchivedChangesDocsTests` compares the canonical requirement with this delta.
- [x] 1.2 [P] Comments of `SeriesExceptionsUndo.seriesHoldsSlot` and the doc of `SeriesExceptionsStoreSource.slotHolders`: a refresh is asked for only after this server wrote and runs in the background; the `storedEvent` lookups behind the renamed names do not refresh. Comments only. Verify: every changed line under `Sources/` is a comment.
- [x] 1.3 [P] The doc of `testARecordTiedByTheOldUIDAloneDoesNotReachARenameNotedBeforeTheRecreation`: the walk starts at the record's own event identifier and follows event identifiers only; it does not claim the test runs the other order.

## 2. Tests

- [x] 2.1 `SeriesRenameTests.testARenameNotedAgainKeepsItsFirstPlace` with marker `spec-example: undo-history-discard / A rename noted again keeps its first place`: note A, B, A, then distinct renames to the cap (A still first) and one past it (A gone, B first). Verify: red under a mutant of `noteRename` that moves a re-noted rename to the end (4 failures, all in this test; `testOnlyASeriesRenameIsNotedAndOnce` stays green under it); green after the restore.
- [x] 2.2 Pins (exactly once) in `SeriesRenameDocsTests`: in the canonical spec the 512-cap sentence, the refresh parenthesis and the two not-covered premises; in the CHANGELOG the two premises; in the release gate the #435 clause, "同一筆再記一次不會移到最後" and the refresh sentence. `ArchivedChangesDocsTests` lists `idd-537-series-rename-guard` and this change, with #537's requirement superseded by this delta. Verify: the docs tests pass after the archive.

## 3. Release gate and records

- [x] 3.1 [P] The #537 release gate's stale-read variant: its own run (steps 1–3 with another title, the Calendar app move, then step 4); the deciding answer is the response text plus a fresh `--cli` `list_events` of GA with `is_recurring`; the expectations are marked as derived; the UID lookup's staleness stays unmeasured by it. Verify: `SeriesRenameDocsTests` pins the new wording.
- [x] 3.2 [P] `tasks.md` entry 1.4 of the archived #537 change: "(and refreshes)" corrected, if the archive path can be edited; otherwise reported as left. Done after the maintainer's orchestrator unlocked the archive protection: entry 1.4 now reads "(which asks for a refresh when this server wrote; the refresh runs in the background)".

## 4. Checks

- [x] 4.1 `swift build --build-tests`; the docs test classes that read a changed file; the full suite once, after the archive (the canonical spec changes only then); removed-test check (none expected).
