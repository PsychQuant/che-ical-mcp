## Why

Verify round 1 of #660 found the first change's condition 3 wrong both ways. It kept `main`'s false "held" answer where the holder at the stale slot was a series an undo recreated (that undo keeps a slot deleted on its own deleted, #285) or one a rename of this server gave a new name, the issue's own symptom with the entry used up. And it refused where `main` was right: an occurrence moved within its day whose true slot a later write brought back. It also found the batch wording ("keeps only this member") wrong, the split-move text promising where the copy is, and the manifest's `undo` summary stating the held answer with no exception.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", replaced: the refusal needs an edited record whose start is a whole number of days from its recorded slot at the same wall-clock time (its zone, the host's without one), and no plain occurrence of the series, under the recorded name, one an undo recreated from it or one a rename gave it, at that start. The text names the start and says to look at the calendar before creating anything; for a split move, that the copy was not looked up and, if still there, is the only version with the edit. A batch keeps the members not yet undone, this one included, and its text says the refused member failed before anything of it was written.
- Code: `StaleSlotCheck` (the grid and the start), `EventKitError.undoSlotUndecidable` carries the start and zone, `UndoOperation.beforeWriteCause`.
- Texts: the `undo`, `delete_event` and `move_events_batch` descriptions, the manifest's `undo` summary (with a `ManifestParityTests` pin), both READMEs, the CHANGELOG, the release gate.
- The first change's archived proposal gets a dated note; its archived delta stays as decided then.

## Non-Goals

- Telling an occurrence moved by whole days on its own from a stale slot: the record does not hold it; such a record is refused.
- Measuring whether an occurrence's exclusion follows a whole-series move (the reverse order), filed as a sister issue.
- Running the release gate on a device.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/EventKit/UndoBatchRestore.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotUndoTests.swift`, `Tests/CheICalMCPTests/StaleSlotRecreatedTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/ManifestParityTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, the archived proposal of `idd-660-stale-slot-undo-refusal`
