## 1. Decision

- [x] 1.1 Write back where a slot is unaccounted for, refuse where none; tests `CollisionYieldTests.testSeveralUnaccountedSlotsAreWrittenBack` (Example "#560 several unaccounted slots are written back"), `testNoUnaccountedSlotRefuses` (Example "#560 no unaccounted slot is refused"), `testAnotherEditedOccurrencesRecordedSlotIsAccountedFor` (Example "#560 another edited occurrence's slot is not unaccounted"), `testTheRefusalsComeBeforeMainsPath` (Example "#560 the refusals come before main's path")

## 2. Restore

- [x] 2.1 The restorer writes C as a one-off, keeps the first occurrence unflagged, counts one fewer; test `SeriesExceptionsRestorerTests.testTheCollidingRecordIsWrittenBackAndTheOtherExceptionsApply` (Example "#560 restorer writes the colliding record back")
- [x] 2.2 The net after the write and its precedence; tests `testACollisionTheRecreatedSeriesDoesNotMatchRollsBack` (Example "#285 a colliding record the recreated series does not match is deleted again"), `testADecidedWriteBackTakesPrecedenceOverTheOrdinaryMismatch` (Example "#285 a decided write-back takes precedence over the ordinary mismatch"), `testADecidedWriteBackIsRefusedWhenTheRecreatedSeriesStartsElsewhere` (Example "#285 a decided write-back is refused when the recreated series starts elsewhere")
- [x] 2.3 Store level, the calendar before the delete in three zones; tests `ZonedSeriesUndoOnMainTests.testTheWholeSeriesUndoAfterAMoveByOnePeriodKeepsEveryOccurrence` (Example "#560 moved one period later"), `testAnEditedOccurrenceMovedBeforeTheFirstSlotIsWrittenBackThroughTheSeriesObject` (Example "#560 edited occurrence moved before the first slot"), `testALaterMoveReadThroughAStandInIsWrittenBack` (Example "#560 later move read through a stand-in"), `testARecordWithOtherExceptionsIsWrittenBackAsBefore` (Example "#560 record with other exceptions"), `testShapesTheRecordCannotTellApartComeBackAsBefore` (Example "#560 shapes the record cannot tell apart come back as before"), `CollisionChainUndoTests.testWithBDeletedBothEditsComeBackAsBefore` (Example "#560 the colliding edited occurrence written back and its own delete undone"), `testWithBKeptBothComeBackAsOneOffs` (Example "#560 the colliding record written back beside another edited occurrence")

## 3. Forecast and notes

- [x] 3.1 The advance note says the write-back; tests `SeriesDeleteForecastTests.testTheDeleteForecastsTheCollidingRecordWrittenBack` (Example "the delete forecasts the colliding record written back"), `testTheDryRunForecastsTheCollidingRecordWrittenBack` (Example "the dry run forecasts the colliding record written back"), `testTheDeleteForecastsARefusalWhereTheSlotCannotBeIdentified` (Example "the delete forecasts a refused undo")

## 4. Verification

- [x] 4.1 Full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles) at the final head: results in the Implementation Complete of this round
