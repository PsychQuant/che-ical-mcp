## Problem

The `/RID=` digits of a timed occurrence edited on its own are an instant when it was first edited while its series had a time zone, and its slot's wall-clock time written as UTC when it had none (#539, measured on iCloud); one series can hold both. Four readers took the instant reading only: the create-undo check of a series (an occurrence moved by exactly the host's UTC offset read as unmoved, so the undo could delete it), the #416 day check, the #509 rule-end check, and `occurrence_date` through an occurrence's own identifier (PsychQuant/che-ical-mcp#557, #569).

## Root Cause

Each reader turns the digits into one instant, while they stand for one of two, which cannot be told apart from the digits or the series' current zone.

## Proposed Solution

Accept nothing that was refused before (Choice Default Record on #557's Diagnosis): the create-undo check keeps the instant comparison and also needs the series' time of day; the day check and the rule-end check use both readings for a timed occurrence with no zone of its own (the rule-end check also for a series with none); `occurrence_date` compares both readings' days for a timed occurrence with no zone of its own, as #565 does for midnight digits.

## Non-Goals

- Choosing the right reading (placement on the rule's slots, #539's plan step 5): needs device cells; #557 and #569 stay open for the refuse side.
- The #503 verdict (#553), the whole-series delete undo and the #321 slot guard (#539).

## Capabilities

### New Capabilities

- `rid-two-readings`: the two readings of a timed recurrence ID, and readers that refuse where they could disagree.

### Modified Capabilities

- `create-undo-edited-occurrences`: the time-of-day condition.
- `occurrence-date-own-identifier`: the second reading for a timed occurrence with no zone of its own.

## Impact

- Affected code: `UndoPostStateGuard.swift`, `DetachedOccurrenceSpan.swift`, `EventKitManager.swift`, `RuleEndShift.swift`, `EventKitManager+RuleEndShift.swift`, `OccurrenceDateMatch.swift`.
- Tests: `RIDTwoReadingsTests`, `RIDTwoReadingsWiringTests`; four source pins rewritten.
- Texts: both READMEs, `CHANGELOG.md` `[Unreleased]`.
