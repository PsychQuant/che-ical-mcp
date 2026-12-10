> Note (2026-12-09, #669): these entries describe this change's own texts; the third fix round (`idd-658-fix3`) replaced the refresh wording of 1.1 and 1.4 and the stale-read run's reporting text of 1.4, and #669 reworded the refresh wording again and replaced the third fix round's reporting rule with two closed formats. The entries are as archived.

## 1. Texts

- [x] 1.1 The requirement "The occurrence slot check follows a series this server renamed" (this change's delta) and the CHANGELOG #537 entry: the refresh is asked for when this server wrote or attempted a write, or one of its reads marked the store stale, and once more after a missed calendar read; a noted return to A is covered only while the rename is kept and reached from the record's event identifier. Verify: `SeriesRenameDocsTests` pins the new wording in the CHANGELOG and, after the archive, in the canonical spec; `ArchivedChangesDocsTests` compares the canonical requirement with this delta.
- [x] 1.2 [P] Comments of `seriesHoldsSlot`, `slotHolders`, `restoreCalendar(for:kind:)`, `eventCalendarsForRestore`; the `OccurrenceOriginWiringTests` message; the description of `testAOneOffEventHasNoIsRecurringKey`. Verify: every changed line under `Sources/` is a comment.
- [x] 1.3 [P] Archived tasks: a dated note at the top of `idd-658-series-rename-guard-texts/tasks.md`; #537 entries 1.4 and 1.5 worded to what the code does.
- [x] 1.4 The #537 gate: the refresh sentence and the stale-read run (flag cleared before the move with a wait, refresh during the undo not observed, actor and whole-series move without AppleScript, stop before `undo` on a wrong top record, GC's source, public text). Verify: `SeriesRenameDocsTests` pins the run's decisive sentences.

## 2. Pins

- [x] 2.1 `SeriesRenameDocsTests`: the #537 delta's cap sentence and UID-alone item; the session-read sentence and step h; negative pins for the old refresh attribution in the CHANGELOG #537 entry (up to its last sentence) and the #537 gate section, and the spec's negatives scoped to the rename requirement, each slice asserted non-empty and shorter than its file; the #321 step the one-off result refers to pinned by its own heading. `ArchivedChangesDocsTests` lists this change and records the requirement as superseded for `idd-658-fix1`.

## 3. Checks

- [x] 3.1 `swift build --build-tests`; the touched classes and the docs tests reading a changed file; the full suite once at the final head, after the archive; removed-test check.
