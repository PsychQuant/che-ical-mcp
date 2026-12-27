## Problem

A time alone (`02:30`) sent on the day the clock moves forward over it is read as a later time, with no word to the caller; the date-time form of the same time is refused (#637, #567).

## Root Cause

`Calendar.date(from:)` answers the moved time for a time that does not exist.

## Proposed Solution

Compare what was read with what was asked, and refuse a skipped time as the date-time form does.

ASSUMPTION: the issue leaves open whether to refuse or to report the move; refusing is the default taken, recorded in the Diagnosis.

## Non-Goals

- The text for a date alone whose midnight is skipped (#638).
- Values that are no time of day, such as `24:00`: read as before.

## Success Criteria

- Tests with a fixed day on both sides of a gap.

## Impact

- Affected specs: skipped-wall-time
- Affected code: Sources/CheICalMCP/FlexibleDate.swift, Tests/CheICalMCPTests/SkippedWallTimeTests.swift
