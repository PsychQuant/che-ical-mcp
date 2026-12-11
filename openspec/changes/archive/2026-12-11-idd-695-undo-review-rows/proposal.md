## Why

A cross-model review of #659 and #665 as merged (Codex, reading the repository) found three MEDIUM and two LOW rows about the undo of a whole-series delete (#695). One has a narrow fix; the others are limits of what the record holds, or texts that say less than the code does.

## What Changes

- Row 3: an edited occurrence kept apart (#665) is written back only when the record's windows leave no gap between them. With a gap, the slot it left may be one in the gap, which the rule brings back there: the one-off would be one event too many.
- Rows 1 and 2 are stated as known limits where the count and the write-back are described: a hidden deletion (#560's limit (a)) can make #659's count one too low where it read right before, and one set of taken slots serves both the count and the choice of which occurrence kept apart is written.
- Row 4: the `undo_history` line says an occurrence recorded outside the checked windows comes back only when it starts at a slot the record leaves unaccounted for.
- Row 5: the texts say that a slot is left out once, and that the record written back at the first slot takes its slot first.

## Non-Goals

- Deciding rows 1 and 2 from the record: it holds each edited occurrence's start, not the slot it left (#673).
- Whether a store lists two edited occurrences at one start: not measured.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the condition for writing an occurrence kept apart, the known limits, the listing line.

## Impact

- `Sources/CheICalMCP/EventKit/SeriesExceptions.swift` (the windows check), `EventKit/DeleteUndo.swift` (the listing line), `Server.swift` (two tool descriptions), `mcpb/manifest.json`.
- `README.md`, `docs/UNDO_HISTORY.md`, `CHANGELOG.md`.
- Tests: `SeriesExceptionsRestorerTests` (the gap), the text pins.
