## 1. Readers

- [x] 1.1 `UndoPostState.wallClockReading(ofRID:isAllDay:zone:)`: the digits' UTC civil time in the zone; none for all-day or where the readings are one instant; a skipped wall-clock time still gives a value. Verify: `RIDTwoReadingsTests`, marker `spec-example: rid-two-readings / the wall-clock reading of the digits`.
- [x] 1.2 Reader 1, `UndoPostState.keepsSeriesTimeOfDay` in `differsFromSeries`: a timed occurrence with a `/RID=` slot is unmoved only at the series' time of day in the series' zone. Verify: `RIDTwoReadingsTests` (the moved-by-offset shape, instant digits at the slot, a grid against `main`'s comparison: counted ⊇ `main`, equal for instant digits); markers `an occurrence moved by the host's offset is counted`, `an occurrence at its slot with instant digits`.
- [x] 1.3 Reader 2, `DetachedOccurrenceSpan.originalDays` and the weekday / `days_of_month` loops in `updateEvent`. Verify: `RIDTwoReadingsTests` (first day equals `main`'s `originalDay` on six hosts), `RIDTwoReadingsWiringTests`; marker `both days of an occurrence with no zone`.
- [x] 1.4 Reader 3, `RuleEndShift.Listed.wallSlot`, `place`, and the listing in `ruleEndShiftRefusal`. Verify: `RIDTwoReadingsTests` (passes on `main`'s reading, refused now), `RIDTwoReadingsWiringTests`; marker `a reading moved past the rule end refuses`.
- [x] 1.5 Reader 4 (#569), `OccurrenceDateMatch.answer`: the date reading also for a timed occurrence with no zone of its own. Verify: `RIDTwoReadingsTests` (#569's example; every `.matches` was `main`'s on six hosts; zoned equal), `OccurrenceDateMatchCellTests`; marker `spec-example: occurrence-date-own-identifier / #569's example`.

## 2. Texts

- [x] 2.1 `CHANGELOG.md` `[Unreleased]` (Changed, BREAKING behaviour; the #543 entry's sentence on non-midnight digits amended) and both READMEs, pinned in `RIDTwoReadingsDocsTests` (each phrase once). No tool description states the old behaviour (`undo` already names occurrences edited on their own; the `.undetermined` text is #543's), so `Server.swift` and `mcpb/manifest.json` are unchanged.

## 3. Checks

- [x] 3.1 Rewritten source pins for the new wiring: `AllDayOccurrenceSlotWiringTests.testTheScanPassesTheFacesItBuilds`, `DetachedOccurrenceSpanTests.testTheWeekdayCheckReadsTheEventsOwnRulesAndTheOriginalDay`, `MonthDayCheckTests.testCreateAndUpdateGoThroughTheCheck`, `UpdateEventRefusalOrderTests.testTheWeekdayCheckUsesThePlannedAllDayState`.
- [x] 2.2 `.claude/rules/mcp-binary-version-testing.md`: a #557/#569 release-gate section (the occurrence's zone after an edit while the series has none, #569's example, a create-undo control), not blocking a tag.
- [x] 3.2 22 mutants (15 code, 7 text), each seen red.
- [x] 3.4 A grid for the rule-end check: every end `main`'s slots lose is still lost (`testEveryEndMainRefusedIsStillRefused`).
- [x] 3.3 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name): none removed, 17 added, 4 source pins rewritten (1.x and 3.1).
