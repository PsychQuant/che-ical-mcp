## Problem

A date alone on a day whose midnight the zone skips is refused, where an instant is needed, with "is not a valid date … Supported formats: …" (#638). The date and its form are valid; its 00:00 does not exist.

## Root Cause

The date path falls through to the refusal of a value that is no date.

## Proposed Solution

A refusal of its own that names the date, the zone and the first time of the day. The refusal of a skipped date-time (#567) also says that a value with an offset is another local time, and, where a date alone is taken for a whole day, to send that.

## Non-Goals

- Accepting more than today.
- The text for a day the zone skips whole.
- A time alone (#637).

## Success Criteria

- Tests in zones with a skipped midnight, one of them in a process whose own zone has one.

## Impact

- Affected specs: skipped-wall-time
- Affected code: Sources/CheICalMCP/FlexibleDate.swift, Sources/CheICalMCP/EventKit/AllDayRange.swift, Tests/CheICalMCPTests/SkippedMidnightDateTests.swift, Tests/CheICalMCPTests/SkippedWallTimeTests.swift, Tests/CheICalMCPTests/EventCreateHandlerTests.swift, Tests/CheICalMCPTests/AllDayStoredDaysTests.swift
