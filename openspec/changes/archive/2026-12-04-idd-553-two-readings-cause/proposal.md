## Problem

In a timed series with no time zone, an occurrence edited while it had none carries its original time after `/RID=` as the slot's wall-clock time written as UTC (#539). The #503 check of `update_event` reads it as an instant, so on a Mac not at UTC offset 0 it falls where the rule gives none and the check refuses with "a listed occurrence falls where the rule gives none" (PsychQuant/che-ical-mcp#553).

## Root Cause

`deletedOccurrenceVerdict` passes each listed occurrence's `/RID=` instant to `DeletedOccurrenceCheck.verdict`, which expands the floating rule in this Mac's zone. The two readings of the digits differ by the Mac's UTC offset, so the instant reading is off the rule.

## Proposed Solution

Keep every pass/refuse decision (Choice Default Record on #553's Diagnosis: letting the write through depends on unmeasured store behaviour, and the zone write was measured to duplicate occurrences). `verdict` takes the instant readings of the listed occurrences whose `/RID=` reads two ways (an occurrence edited on its own of a timed series with no zone, whose `UndoPostState.wallClockReading` in this Mac's zone is another instant), and inside its existing off-rule branch names a new cause, `editedSlotTwoReadings`, when every off-rule slot is one of them.

## Non-Goals

- Letting such a write through (placement on the rule's slots; device cells MB and R1): stays open on #553.
- A Mac at UTC offset 0, where the same write passes the check: #645.
- Refusing more (any occurrence whose second reading exists): not taken.

## Impact

- Affected specs: `deleted-occurrence-check` (one requirement added).
- Affected code: `Sources/CheICalMCP/EventKit/DeletedOccurrenceCheck.swift`, `Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift`, the `clear_timezone` description in `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`.
