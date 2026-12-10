## 1. The forecast removed, the answer exact

- [x] 1.1 Remove the forecast of what #673 would lift; one statement of cause and one pointer on every surface. Test: `UndoForecastDocsTests.testTheKnownLimitsOfThePremiseChecksAreStated`.
- [x] 1.2 The answer: limit (b) for the written-back occurrence at the slot it left, any of the others, the batch count from the records. Tests: `SeriesExceptionsRestorerTests.testTheHedgeOnOtherEditedRecordsFollowsTheRecord` (Example "#560 the answer hedges its count where the record holds other edited occurrences") and `SeriesExceptionsRestorerTests.testTheBatchAnswerHedgesOnlyWhereAWrittenBackRecordHoldsOtherEdits` (Example "#560 a batch answer hedges where a written-back record holds other edited occurrences").

## 2. Verification

- [x] 2.1 After merging origin/main, run the full suite in the host zone, and the affected classes under TZ=UTC and TZ=America/Los_Angeles. The results go in this round's Implementation Complete.
