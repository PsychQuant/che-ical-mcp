## 1. Refusal

- [x] 1.1 `EventKitManager.refusesAllDayOnTimedOccurrence(onOccurrence:span:applyToAll:storedAllDay:resultAllDay:)` and `timedOccurrenceAllDayReason`. Verify: `TimedOccurrenceAllDayTests` red on a stub first (2 of 4 failed; the two tests of the shapes not refused pass on a stub that refuses nothing), then green; marker `spec-example: timed-occurrence-all-day / shapes`.
- [x] 1.2 The call in `updateEvent`, after the date plan and before the first assignment, with the resolved object's flag and the planned flag. Verify: `TimedOccurrenceAllDayWiringTests` red first (2 of 2), then green.

## 2. Texts and gate

- [x] 2.1 `update_event` description (`Server.swift`) and `mcpb/manifest.json`; pinned in `ManifestParityTests.testUpdateEventSaysOneTimedOccurrenceIsNotMadeAllDay`.
- [x] 2.2 Both READMEs, `CHANGELOG.md` `[Unreleased]` (Changed, BREAKING behaviour).
- [x] 2.3 `.claude/rules/mcp-binary-version-testing.md`: #543 step 3 setup, and a #564 section with cells C1–C7 for a session with a calendar grant.

## 3. Checks

- [x] 3.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name); mutants, each seen red. (3685 tests, 1 skipped, 0 failures in each zone; no test removed by (file, name); 12 mutants, all red.)
