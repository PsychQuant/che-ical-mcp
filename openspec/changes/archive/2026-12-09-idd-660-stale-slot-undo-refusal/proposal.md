## Why

An occurrence edited on its own keeps its original slot in its `/RID=` when the whole series is moved; after a move by whole periods (measured on iCloud for a daily +24 h move, #560) that slot is another slot of the moved series, held by the series' own occurrence there. The #321 check answered that the deleted occurrence was already restored by its series and wrote nothing, while the occurrence's own day stayed empty (#660). The maintainer chose to refuse where the check cannot decide (decision 2026-12-09, option B of the Diagnosis).

## What Changes

- Spec `undo-history-discard`: a new requirement, "An occurrence's own delete is refused where the slot check cannot decide": where #321's check finds the slot held, the record is of an occurrence edited on its own, its recorded start is not at its recorded slot, and only the recorded series itself (no series an undo recreated from it, none a rename of this server gave it) holds the slot, the undo is refused: nothing written, the entry kept, the text says the check cannot decide and ends with the `discard_id` way on. It covers `undoDeleteOccurrence` (a span `this` delete; a split move's source, in a move's words, the copy not looked up) and `recreateDeletedEvent` (an occurrence edited on its own deleted by its own identifier as an event). In a batch the members undone before it stay undone and the entry keeps only this member.
- Code: `StaleSlotCheck`, `EventKitError.undoSlotUndecidable`, one call in each held branch, `kind` passed to `undoDeleteOccurrence`.
- Texts: the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG, a release-gate section.

## Non-Goals

- Telling a stale `/RID=` from a true hold (the store gives no other evidence); a record of this shape is refused, not restored.
- `mcpb/manifest.json`: its `undo` summary never states the held answer for an occurrence's own delete, and its split-move clause stays true.
- Any change to the held answer outside the three conditions, or to `OccurrenceSlotGuard.isHeld` / `seriesHoldsSlot`.
- Running the release gate on a device.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: one added requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift` (new), `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/EventKitManager+SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotUndoTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/UndoCalendarMissingTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`

> **Note (2026-12-09, verify round 1 of #660):** two statements above were wrong and are not rewritten here: the batch entry keeps the members not yet undone, this one included, not "only this member"; and condition 3 (only the recorded series holds the slot, none recreated or renamed from it) kept `main`'s false answer for a recreated or renamed holder and refused where `main` was right for an occurrence moved within its day. The requirement was replaced by the change `idd-660-fix1`.

> **Note (2026-12-10, verify round 2 of #660):** a third statement above was also wrong: the Non-Goal that `mcpb/manifest.json`'s `undo` summary "never states the held answer for an occurrence's own delete". It did state that answer with no exception (verify round 1, row 3); `idd-660-fix1` changed the summary to carry the exception.
