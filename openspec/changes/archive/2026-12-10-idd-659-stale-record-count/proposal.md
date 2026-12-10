## Why

The undo of a whole-series delete counts as deleted on its own every slot of the recreated series that the record does not account for. When an occurrence edited on its own carries a stale `/RID=` that names a later slot of the moved series, and a plain occurrence keeps that slot, the slot the edited occurrence left is unaccounted for and was counted, although nothing was deleted on its own there (#659). The calendar came back right; the answer's count was one too many.

## What Changes

- The count leaves out one unaccounted slot for each recorded edited occurrence whose recorded slot a plain occurrence also keeps (a stale record) and that starts at an unaccounted slot, each slot for one record at most.
- Where such an occurrence starts at no unaccounted slot (it was also moved by its own edit), the record cannot show which slot it left and the count is left as it was.
- Nothing that is written, removed or refused changes. Only the count in the answer changes.
- The known limit (a) of #560 is restated on every surface: the count is one too high only for an edited occurrence recorded at a later plain slot that starts at no unaccounted slot.

## Non-Goals

- The slot an edited occurrence left is still not recorded (#673: EventKit's `occurrenceDate` equals the occurrence's start, measured 2026-12-10, so it cannot supply it).
- #665's shapes.

## Capabilities

### Modified Capabilities

- `undo-history-discard`: the requirement 「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」 gains the count rule and two Examples; the Example 「#560 known limit, a record at a later plain slot」 now reads 0.

## Impact

- `Sources/CheICalMCP/EventKit/SeriesExceptions.swift` (`SeriesExceptionsRestorer.restore`), the `delete_event` and `undo` descriptions, `mcpb/manifest.json` (one clause of the long description), both READMEs, the changelog, the release-gate rules.
- Tests: `ZonedSeriesUndoOnMainTests`, `FloatingSeriesUndoMatrixTests`, `UndoSlotComparisonWiringTests`, `UndoSlotComparisonScalingTests`.
