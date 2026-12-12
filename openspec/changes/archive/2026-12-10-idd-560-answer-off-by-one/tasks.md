## 1. The answer and the limits

- [x] 1.1 The answer names no direction and lists no cases. Tests: `SeriesExceptionsRestorerTests.testTheHedgeOnOtherEditedRecordsFollowsTheRecord` (Example "#560 the answer hedges its count where the record holds other edited occurrences") and `SeriesExceptionsRestorerTests.testTheBatchAnswerHedgesOnlyWhereAWrittenBackRecordHoldsOtherEdits` (Example "#560 a batch answer hedges where a written-back record holds other edited occurrences").
- [x] 1.2 Record a written-back record holding a record at a later plain slot. Test: `ZonedSeriesUndoOnMainTests.testKnownLimitARecordAtALaterPlainSlotCountsOneTooMany` (Example "#560 known limit, a record at a later plain slot").
- [x] 1.3 Scope #673 and state limit (a) as the code counts it, on every surface. Tests: `UndoForecastDocsTests.testTheKnownLimitsOfThePremiseChecksAreStated` and `ManifestParityTests`.

## 2. Verification

- [x] 2.1 Run the full suite in the host zone, and the affected classes under TZ=UTC and TZ=America/Los_Angeles, at the final head. The results go in this round's Implementation Complete.
