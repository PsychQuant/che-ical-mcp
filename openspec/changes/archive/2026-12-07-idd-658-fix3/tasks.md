> Note (2026-12-09, #669): #669 replaced the refresh wording of 1.1 and 1.2 and, of what 1.4 describes, the stale-read run's one reporting rule (now two closed formats) and the matching of answers by how they begin (now by how the answer's `message` begins). The entries are as archived.

## 1. Texts

- [x] 1.1 The requirement "The occurrence slot check follows a series this server renamed" (this change's delta) and the CHANGELOG #537 entry: a refresh only when a call of this server marked the store stale since the last refresh; a noted return covers a holder told by UID alone only when the renamed series is found in A with that UID at the check. Verify: `SeriesRenameDocsTests` pins the new wording in the CHANGELOG and, after the archive, in the canonical spec; `ArchivedChangesDocsTests` compares the canonical requirement with this delta.
- [x] 1.2 [P] The same freshness wording in the comments of `seriesHoldsSlot` (both agree on which read can ask), `slotHolders`, `restoreCalendar(for:kind:)`, `eventCalendarsForRestore` and `reminderListsForRestore`; the `OccurrenceOriginWiringTests` message; the description of `testTheCalendarReadChecksAccessThenRefreshes`. Verify: every changed line under `Sources/` is a comment.
- [x] 1.3 [P] Archived records: the first change's proposal sentence back to its archived wording with a dated note; dated notes on the `idd-658-fix1` tasks and the `idd-658-fix2` proposal; 1.2 in the note on the first change's tasks.
- [x] 1.4 The #537 gate's stale-read run: the reporting rule, the session read before step b, the checks of step b, no #321 dependency, matching by how the answer begins and `is_recurring` absent. Verify: `SeriesRenameDocsTests` pins the rule, the checks and step f.

## 2. Pins

- [x] 2.1 `SeriesRenameDocsTests`: the section helper asserts an end marker after the start; step f; the #537 delta's move-back item through its last clause; negatives for the removed reporting sentence. `ArchivedChangesDocsTests` lists this change and records the requirement as superseded for `idd-658-fix2`.

## 3. Checks

- [x] 3.1 `swift build --build-tests`; the touched classes and the docs tests reading a changed file; the full suite once at the final head, in the foreground, after the archive; removed-test check.
