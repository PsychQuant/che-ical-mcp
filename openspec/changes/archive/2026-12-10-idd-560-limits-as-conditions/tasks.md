## 1. Limits as conditions, the answer hedged

- [x] 1.1 Hedge the answer's count. Tests: `SeriesExceptionsRestorerTests.testTheHedgeOnOtherEditedRecordsFollowsTheRecord` (Example "#560 the answer hedges its count where the record holds other edited occurrences") and `SeriesExceptionsRestorerTests.testTheBatchAnswerHedgesOnlyWhereAWrittenBackRecordHoldsOtherEdits` (Example "#560 a batch answer hedges where a written-back record holds other edited occurrences").
- [x] 1.2 Record the general condition of known limit (a) as current behaviour. Tests: `ZonedSeriesUndoOnMainTests.testKnownLimitAStaleRecordWithItsOwnSlotPastTheWindowCountsOneTooFew` (Example "#560 known limit, a stale record whose own slot is past the window") and `SeriesExceptionsRestorerTests.testKnownLimitTwoRecordsNamingOneSlotCountOneTooMany` (Example "#560 known limit, two records name one slot").
- [x] 1.3 State the limits as conditions on every surface. Tests: `UndoForecastDocsTests.testTheKnownLimitsOfThePremiseChecksAreStated` and `ManifestParityTests`.

## 2. Remaining LOW rows

- [x] 2.1 The two premise refusals through the tool, batch, listing and advance note. Test: `CollisionRefusalHandlerTests.testEachRefusedShapeWritesNothingKeepsTheEntryAndDiscardIdRemovesIt` (Example "#560 a refused undo keeps its entry and discard_id removes it").
- [-] 2.2 No collision note beside a record that drops the call's undo: withdrawn in this round. It changes an output (the note), and the dry run and five surfaces would follow, which the round's decision (no change of behaviour) does not cover; verify r8 row 15 stays open.

## 3. Verification

- [x] 3.1 Run the full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles) at the final head. The results go in this round's Implementation Complete.
