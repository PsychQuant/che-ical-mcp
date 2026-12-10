## Why

After a whole-series move by two or more periods, the stale `/RID=` of an occurrence edited before the move names a slot before the window a whole-series delete checks. The capture kept an edited occurrence only when its recorded slot was inside the windows, so the record held no edit; the undo removed the slot the occurrence left, counted it as deleted on its own and lost the occurrence (#665, shape (a)).

## What Changes

- The capture keeps an edited occurrence whose recorded slot is outside the windows while it starts inside them, apart from the records compared with the recreated series (`SeriesExceptions.strays`).
- Where the record is applied, the undo writes each of them back as a one-off event at its start, with its edit, and leaves the unaccounted slot it starts at out of the count (the rule of #659).
- One that starts at the series' first slot is the first occurrence itself: kept from the rule, not written, as a record at the anchor is.
- The maintainer chose this over the Diagnosis's default (restore from the rules alone) on 2026-12-10.

## Non-Goals

- Shape (b) of #665: a record whose plain first occurrence was deleted or edited on its own. The record cannot tell it apart (#673: `occurrenceDate` equals the start).
- An edited occurrence recorded and starting outside the windows: left to the rule, as before.

## Capabilities

### Modified Capabilities

- `undo-history-discard`: the requirement 「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」 gains the rule and one Example; the Y' clause of the Example 「#560 shapes the record cannot tell apart come back as before」 now reads the calendar as before.

## Impact

- `Sources/CheICalMCP/EventKit/SeriesExceptions.swift` (the record, the capture, the restore); the descriptions, the manifest, both READMEs, the changelog, the rules file.
- Tests: `ZonedSeriesUndoOnMainTests`, `FloatingSeriesUndoMatrixTests`.
