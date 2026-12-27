## Problem

An event over the night a zone moves to summer time is listed an hour short: 22:00 to 05:00 reads 22:00 to 04:00. An all-day event on a day whose midnight is skipped, made timed with `all_day: false` alone, ends at 00:59:59 of the next day (#566).

## Root Cause

EventKit lists a timed event without recurrence rules with an end that is short by the skipped time when the event ends on the day of the change. The event looked up by its identifier has the right end. The second one is the store's own conversion.

## Proposed Solution

Where events are listed, take the stored event when its start is the same and its end is later by exactly the skipped time. After `all_day: false` alone, write the first and last second of the event's days when the store gives others.

## Non-Goals

- Which events a range finds: that is EventKit's answer, made with its own end.
- A conversion of one occurrence of an all-day series (#570).

## Success Criteria

- On iCloud, the events measured in the Diagnosis read back as written, one-off and edited on their own.

## Impact

- Affected specs: `listed-event-end` (new), `all-day-skipped-midnight`
- Affected code: Sources/CheICalMCP/EventKit/ListedEventEnd.swift, Sources/CheICalMCP/EventKit/EventRangeQuery.swift, Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift, Sources/CheICalMCP/EventKit/UndoPostStateGuard.swift, Sources/CheICalMCP/EventKit/AllDayRange.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Tests/CheICalMCPTests/ListedEventEndTests.swift, Tests/CheICalMCPTests/AllDayRangeTests.swift, README.md, README_zh-TW.md, CHANGELOG.md
