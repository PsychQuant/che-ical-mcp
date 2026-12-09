## 1. Documents in step and known limits

- [x] 1.1 Record known limit (a) as current behaviour. Test: `ZonedSeriesUndoOnMainTests.testKnownLimitASecondStaleRecordPastTheWindowCountsOneTooFew` (Example "#560 known limit, a second stale record past the window").
- [x] 1.2 Make the half-second row of the stand-in Example real. Test: `CollisionYieldTests.testAStandInRefusesACountRuleAndAnEditBeforeTheStart` (Example "#560 an edit before the start read through a stand-in refuses").
- [x] 1.3 State the full refusal list in the manifest and the known limits on every surface. Tests: `ManifestParityTests` and `UndoForecastDocsTests.testTheKnownLimitsOfThePremiseChecksAreStated`.

## 2. Verification

- [ ] 2.1 Run the full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles) at the final head. The results go in this round's Implementation Complete.
