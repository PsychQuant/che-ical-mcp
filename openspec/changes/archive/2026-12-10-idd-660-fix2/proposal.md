## Why

Verify round 2 of #660 found one blocking row and six in-scope rows. The blocking row is a shape the rule leaves to `main`: an occurrence moved within its day on its own, whose whole series is then moved by one period, then deleted by its own identifier and that delete undone, may still get the held answer with the entry used up. The maintainer decided on 2026-12-10 that the rule stays as it is and the shape becomes a stated limit, because whether an occurrence with an edited time follows a whole-series move is unmeasured (#560 measured a retitled one only). The other rows: the refusal printed only the start, so the reader could not apply its own caveat for an occurrence moved on its own; it said no occurrence of the series starts at the start, while condition 3 rules out only plain ones; the two SHALLs on the text had no test; and the texts did not say the same on every surface (the zh-TW split-move sentence lacked the slot-held precondition, the `delete_events_batch` description had no exception, and the marked docs test did not exercise all of its Example).

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: the refusal names the start and the recorded slot in the record's zone, says no occurrence that follows the series' rule starts at the start and that one edited on its own found there is a different occurrence, and says that for an occurrence moved on its own the occurrence at the recorded slot is its rule slot come back. A closed list of stated limits (a) to (d) is added, with (b) the shape of the blocking row. Examples are added for the text in the record's zone (own delete, split move, batch member), for limits (b) and (d), for a move across a daylight-saving change and for an all-day record; the docs Example names a closed table of surfaces and clauses.
- Code: `EventKitError.undoSlotUndecidable` carries the recorded slot; `StaleSlotCheck.reason` prints it; `StaleSlotCheck`'s documentation lists the limits.
- Texts: the `undo`, `delete_event`, `delete_events_batch` and `move_events_batch` descriptions, both READMEs, the CHANGELOG, the release gate (the conditions stated once, a step for limit (b), a step for the `delete_events_batch` path, step 5's controls corrected). `mcpb/manifest.json` is not changed: its `undo` summary already states the exception and a batch undo keeping the items not yet restored, and its `delete_events_batch` and `move_events_batch` summaries state no held answer.
- Archived files of the two earlier #660 changes get dated notes only (an open task explained; a third false statement of the first proposal).

## Non-Goals

- Changing the three conditions. Limit (b) stays a limit until #679 measures whether an occurrence with an edited time follows a whole-series move.
- The limit for another plain occurrence at the deleted one's start in the user-facing texts (not a stated limit of the spec before this change; listed in the Implementation Complete).
- The repeated hour of a fall-back change, where condition 2 reads an in-day move of one hour as the same wall-clock time (reported in the Implementation Complete; the rule is not changed in this round).
- Running the release gate on a device.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotLimitsTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, the archived `tasks.md` of `idd-660-fix1` and `proposal.md` of `idd-660-stale-slot-undo-refusal`

> **Note (2026-12-10, after the archive):** the third Non-Goal no longer holds. On the coordinator's decision the code was narrowed to the requirement: condition 2 now also needs another calendar day of the record's zone, so an in-day move in the repeated hour of a fall-back change keeps the held answer (`StaleSlotLimitsTests`). The requirement's text did not change.
