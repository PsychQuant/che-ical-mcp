## Why

Verify round 3 of #660 found two more stale shapes that the requirement's condition 2 (the start a whole number of days from the recorded slot at the same wall-clock time) let through with the held answer and the edit lost: an occurrence retitled, carried by a whole-series move and then moved within its day (only measured behaviour), and a whole-day move where the wall-clock time does not exist on one of the days (a spring-forward gap, an all-day record on a day with no midnight). Each round had found another way for a stale slot to fail condition 2. The maintainer decided on 2026-12-10 to remove condition 2 (decision comment 7573437633 on #660), superseding the first point of the earlier decision of that day.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: two conditions (an occurrence edited on its own; no occurrence that follows the series' rule at its start, under any of the series' names); the shape of the start is not read. The accepted cost and the closed list of shapes not refused are stated. The text says the identifier may still record the original slot (one measurement), tells an occurrence moved on its own and not carried by a later whole-series move from the stale case, and says to give a retried undo up once the occurrence was created by hand. Examples: round 2's stated limits and the round-3 shapes are refused; the accepted cost; the common path with no series move.
- Code: `StaleSlotCheck.mayBeStale` is removed; `refuseIfUndecidable` reads condition 1 and the start holder only; `reason` drops the whole-days sentence.
- Texts: the four descriptions, the manifest's `undo` summary (its condition wording only), both READMEs, the CHANGELOG, the release gate (two conditions; step 6 expects a refusal in both orders; the posting rule covers #679), `StaleSlotCheck`'s documentation.

## Non-Goals

- Telling a stale slot from an occurrence moved on its own whose slot came back: the record does not hold it; such a record is refused (the accepted cost).
- Measuring whether an occurrence's exclusion follows a whole-series move (#679).
- Running the release gate on a device.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotLimitsTests.swift`, `Tests/CheICalMCPTests/StaleSlotRecreatedTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
