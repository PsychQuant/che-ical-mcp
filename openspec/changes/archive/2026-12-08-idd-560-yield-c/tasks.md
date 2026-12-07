## 1. Batch

- [x] 1.1 Refuse a batch holding a refused record in `undoBatch` before the destinations and `restore_available`; test `CollisionRefusalHandlerTests.testAMixedBatchIsRefusedBeforeTheDestinationsAndRestoreAvailable` (Example "#560 a refused member refuses the batch before the destinations and restore_available")
- [x] 1.2 Clear the batch's forecasts and give the call note, real and dry run; tests `SeriesDeleteForecastHandlerTests.testARefusedRowClearsTheBatchForecastsAndTheCallSaysSo` (Example "a refused row clears the batch's forecasts"), `testTheCollisionNotesReachEverySurface` (Example "the collision note has no count"), `SeriesDeleteForecastTests.testADeleteThroughAStandInForecastsWhatTheUndoDoesWithTheCollision` (Example "a delete through a stand-in forecasts what the undo does with the collision")
- [x] 1.3 The partial batch answer carries the refusal; test `CollisionRefusalHandlerTests.testInABatchTheNetAfterTheWriteNamesTheRefusalInThePartialAnswer` (Example "#560 a refusal after the write inside a batch")

## 2. Decision and restore

- [x] 2.1 Yield only to the one candidate; tests `CollisionYieldTests.testAStartMatchIsEvidenceOnlyWithOneCandidate` (Example "#560 a start at one of two candidates is not evidence"), `testAnotherEditedOccurrencesSlotAndStartAreNoCandidates` (Example "#560 another edited occurrence's slot is no candidate"), `ZonedSeriesUndoOnMainTests.testARecordWithOtherExceptionsYieldsOnlyWhenOneSlotIsMissing` (Example "#560 record with other exceptions"), `CollisionChainUndoTests.testWithBDeletedTheSeriesUndoIsRefusedAndBIsRecoveredAfterTheDiscard` (Example "#560 with the edited occurrence's own delete recorded the series undo is refused"), `testWithBKeptOnlyTheCollidingRecordYields` (Example "#560 the colliding record yields beside another edited occurrence")
- [x] 2.2 The order; test `CollisionYieldTests.testTheRefusalsComeBeforeMainsPath` (Example "#560 the refusals come before main's path")
- [x] 2.3 A decided yield takes precedence over the mismatch; tests `SeriesExceptionsRestorerTests.testADecidedYieldTakesPrecedenceOverTheOrdinaryMismatch` (Example "#285 a decided yield takes precedence over the ordinary mismatch"), `testADecidedYieldCommitsTheRestoreWhenTheRecreatedSeriesStartsElsewhere` (Example "#285 a decided yield is refused when the recreated series starts elsewhere"), `testACollisionWithoutAnIdentifiedSlotOfTheRecreatedSeriesRollsBack` (Example "#285 a colliding record whose slot the recreated series does not have")

## 3. History

- [x] 3.1 `undo_history` from the decision; test `CollisionHistoryListingTests.testTheListingFollowsTheDecision` (Example "#560 undo_history says what the undo will do")

## 4. Verification

- [x] 4.1 Full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles) at the final head: `ecf61dad`, 3,905 tests, 1 skipped, 0 failures in each
