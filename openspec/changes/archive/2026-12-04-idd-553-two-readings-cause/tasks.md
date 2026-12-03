## 1. Verdict

- [x] 1.1 `DeletedOccurrenceCheck.verdict` takes `twoReadings`; inside the off-rule branch only, `editedSlotTwoReadings` when every off-rule slot is one of them, else `listedOffRule`. Verify: `DeletedOccurrenceTwoReadingsTests` (+08:00, Los Angeles across daylight saving, UTC, a stray slot, readings on the rule); marker `spec-example: deleted-occurrence-check / the cause by host and listing`.
- [x] 1.2 Every decision as before: `DeletedOccurrenceVerdictEquivalenceTests.testGeneratedCallsWithTwoReadingsDecideAsOnMain` (4,000 generated calls against the frozen `verdictOnMain`, only its off-rule refusal renamed).
- [x] 1.3 `deletedOccurrenceVerdict` passes the instant readings of edited occurrences of a timed series with no zone whose `UndoPostState.wallClockReading` in this Mac's zone is not nil. Verify: `DeletedOccurrenceTwoReadingsWiringTests`.

## 2. Texts

- [x] 2.1 The cause's text, true in `unknownReason`, `accountMoveReason` and `undoAccountMoveReason`. Verify: `DeletedOccurrenceTwoReadingsTests.testTheCauseTextIsTrueInItsThreeFrames`, `DeletedOccurrenceTwoReadingsHandlerTests`.
- [x] 2.2 `CHANGELOG.md` `[Unreleased]`, both READMEs, the `clear_timezone` description. Verify: `DeletedOccurrenceTwoReadingsDocsTests`.

## 3. Checks

- [x] 3.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name).
- [x] 3.2 Mutants, each seen red.
