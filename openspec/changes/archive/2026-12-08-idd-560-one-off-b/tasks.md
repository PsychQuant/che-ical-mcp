## 1. Premise

- [x] 1.1 Refuse a start outside the windows. Tests:
  - `ZonedSeriesUndoOnMainTests.testAnEditedOccurrenceStartingOutsideTheWindowsRefuses` and `CollisionYieldTests.testAnEditedStartOutsideTheWindowsRefuses` (Example "#560 an edited occurrence that starts outside the windows refuses")
- [x] 1.2 Read through a stand-in, refuse a start that is not at an unaccounted slot. Tests:
  - `ZonedSeriesUndoOnMainTests.testAnEarlierMoveReadThroughAStandInRefuses` (Example "#560 an earlier move read through a stand-in refuses")
  - `CollisionYieldTests.testAStandInRefusesACountRuleAndAnEditBeforeTheStart` (Example "#560 an edit before the start read through a stand-in refuses")
- [x] 1.3 The net checks the premise again. Test:
  - `SeriesExceptionsRestorerTests.testACollisionTheRecreatedSeriesDoesNotMatchRollsBack` (Example "#285 a colliding record the recreated series does not match is deleted again")

## 2. Refusals and the chain

- [x] 2.1 Split the reason into its causes. Tests:
  - `CollisionYieldTests.testNoUnaccountedSlotRefuses` and `CollisionRefusalHandlerTests.testEachRefusedShapeWritesNothingKeepsTheEntryAndDiscardIdRemovesIt` (Example "#560 no unaccounted slot is refused")
  - `testTheRefusalsComeBeforeMainsPath` (Example "#560 the refusals come before main's path")
  - `testEachClauseOfMainsFirstCheckGivesMainsPath` (Example "#560 a recorded slot off the rule takes main's path")
- [x] 2.2 Test the chain with the series' undo refused:
  - `CollisionChainUndoTests.testWithTheSeriesUndoRefusedBComesBackAloneAsAOneOff` (Example "#560 a refused series undo and the occurrence's own undo")
- [x] 2.3 Y's record arising from an edited occurrence. Test:
  - `ZonedSeriesUndoOnMainTests.testShapesTheRecordCannotTellApartComeBackAsBefore` (Example "#560 shapes the record cannot tell apart come back as before")
- [x] 2.4 Refuse the batch before any calendar read. Tests:
  - `CollisionRefusalHandlerTests.testAMixedBatchIsRefusedBeforeTheDestinationsAndRestoreAvailable` (Example "#560 a refused member refuses the batch before any calendar read and restore_available")
  - `testInABatchTheNetAfterTheWriteNamesTheRefusalInThePartialAnswer` (Example "#560 a refusal after the write inside a batch")
- [x] 2.5 Forecast queue. Test:
  - `SeriesDeleteForecastTests.testACollisionRefusalClearsTheCountForecastsOfTheBatch` (Example "a refused row clears the batch's forecasts")
- [x] 2.6 The refused forecast. Test:
  - `SeriesDeleteForecastTests.testTheDeleteForecastsARefusedUndo` (Example "the delete forecasts a refused undo")

## 3. Verification

- [x] 3.1 Full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles) at the final head. The results go in the Implementation Complete of this round.
