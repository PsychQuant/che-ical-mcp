## 1. Refusal

- [ ] 1.1 `EventKitManager.refusesAllDayOnTimedOccurrence(onOccurrence:span:applyToAll:storedAllDay:resultAllDay:)` and `timedOccurrenceAllDayReason`. Verify: `TimedOccurrenceAllDayTests` red on a stub first, then green; marker `spec-example: timed-occurrence-all-day / shapes`.
- [ ] 1.2 The call in `updateEvent`, after the date plan and before the first assignment, with the resolved object's flag and the planned flag. Verify: `TimedOccurrenceAllDayWiringTests` red first, then green.

## 2. Texts and gate

- [ ] 2.1 `update_event` description (`Server.swift`) and `mcpb/manifest.json`; pins in `ManifestParityTests` if the summary changes.
- [ ] 2.2 Both READMEs, `CHANGELOG.md` `[Unreleased]` (Changed, BREAKING behaviour).
- [ ] 2.3 `.claude/rules/mcp-binary-version-testing.md`: #543 step 3 setup, and a #564 section with cells C1–C7 for a session with a calendar grant.

## 3. Checks

- [ ] 3.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name); mutants, each seen red.
