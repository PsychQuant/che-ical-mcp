## Problem

`update_event` with span `this` and `occurrence_date`, `all_day: true` and `start_time` / `end_time` both 2026-12-30, on an occurrence of a timed weekly series with `timezone` Asia/Taipei, answered `updated` and stored an all-day occurrence over 2026-12-29 and 2026-12-30 (iCloud, host Asia/Taipei, 2026-11-22). The same call on an occurrence of an all-day series stored 2026-12-30 only (PsychQuant/che-ical-mcp#564).

## Root Cause

Not separated. `updateEvent` sets the planned flag, then the normalized pair (the start of 2026-12-30 and its last second in the host zone), and leaves the occurrence's own zone in place. The stored days are the UTC dates of the two instants written. Three variables move together in the one failing row: the occurrence had a zone of its own, it is one occurrence of a series, and the host is east of UTC. The device cells that would separate them (C1–C7 on the issue's Diagnosis) could not run in this session (no calendar grant).

## Proposed Solution

Refuse the shape before any field is assigned, as the issue's Expected allows: one occurrence (span `this`, not span `all`; an occurrence found by `occurrence_date`, or an occurrence's own identifier) that is timed now and would be all-day after the call (`all_day: true`, with or without dates). The answer says what was measured and that nothing was written, and names no other route (none was measured).

## Non-Goals

- No change to what the write does; the write fix waits for the cells.
- No change for a one-off timed event made all-day (#364 T1/T2, #374), span `all` through the first occurrence's own identifier (#428 (h)), or an all-day occurrence moved with `all_day: true` (#543 steps 1-2).
- #570 (the opposite conversion) is not addressed.

## Capabilities

### New Capabilities

- `timed-occurrence-all-day`: `update_event` refuses to make one timed occurrence of a series all-day on its own.

### Modified Capabilities

(none)

## Impact

- Affected specs: new capability `timed-occurrence-all-day`.
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift` (`refusesAllDayOnTimedOccurrence`, `timedOccurrenceAllDayReason`, the call in `updateEvent`).
- Texts: `update_event` description in `Server.swift`, `mcpb/manifest.json`, both READMEs, `CHANGELOG.md` `[Unreleased]`, `.claude/rules/mcp-binary-version-testing.md` (#543 step 3, a #564 gate section).
