> Note (2026-12-07, #658): this proposal describes the change as archived on 2026-12-06. Since this issue's fix rounds, `ArchivedChangesDocsTests` compares the canonical requirement with the delta of the latest of #658's fix changes and records the requirement of #537's delta and of this delta as superseded. One sentence below was reworded in place on 2026-12-07 and has been put back to its archived wording.

## Why

PR #655's round-5 verify left LOW findings on #537's texts (#658): two code comments and a protocol doc say the check reads after a refresh, which `refreshIfNeeded` does not guarantee; a test doc gives a reason the texts no longer give; the spec, the CHANGELOG premises and three gate phrases changed in round 5 are not pinned; "a rename noted again keeps its first place" has no test; the gate's stale-read variant cannot be told apart by any response; and "moved back … without another change" does not say which change.

## What Changes

- Spec `undo-history-discard`, requirement "The occurrence slot check follows a series this server renamed": the not-covered clause says the undo's move back kept the series' new identifiers, and that a move back giving new identifiers notes a rename in A and is covered; a new Example, "A rename noted again keeps its first place". The CHANGELOG #537 entry uses the same wording.
- Comments only under `Sources/`: `seriesHoldsSlot` and the `slotHolders` protocol doc say that a refresh is asked for only after this server wrote, that it runs in the background, and that the `storedEvent` lookups behind the renamed names do not refresh.
- The doc of `testARecordTiedByTheOldUIDAloneDoesNotReachARenameNotedBeforeTheRecreation` gives the walk reason.
- A test, `testARenameNotedAgainKeepsItsFirstPlace`, seen red under a mutant that moves a re-noted rename to the end.
- Pins in `SeriesRenameDocsTests` (canonical spec, CHANGELOG premises, release gate) and this change listed in `ArchivedChangesDocsTests`, with #537's requirement compared with this delta.
- The #537 release gate's stale-read variant becomes its own run, decided by the response text and a fresh `--cli` read of `is_recurring`; it says the UID lookup's staleness stays unmeasured.
- `tasks.md` entry 1.4 of the archived #537 change: "(and refreshes)" corrected, if that path can be edited.

## Non-Goals

- Any change to what the binary does; only comments change under `Sources/`.
- Relabelling the round headings of #537's `tasks.md` (each is named after the verify round whose findings it addresses).
- Running the release gate on a device.
- Editing #537's archived spec delta: it keeps the text decided then; this change's delta supersedes its requirement.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the not-covered clause of the rename requirement, and an Example for a rename noted again.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift` (comments), `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesRenameTests.swift`, `Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, `openspec/changes/archive/2026-12-05-idd-537-series-rename-guard/tasks.md`
