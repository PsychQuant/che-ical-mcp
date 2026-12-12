## Why

PR verify round 1 of #658 found that the stale-read run added to the #537 release gate could not reach either of its results, that the refresh was attributed to the listing while the read of the recorded calendar just before the check is what asks for it, and that the move-back item of the not-covered list left a UID-only change in neither branch and named only one path to the same miss.

## What Changes

- Spec `undo-history-discard`, requirement "The occurrence slot check follows a series this server renamed": the refresh parenthesis names the read of the recorded calendar as the step that asks for the refresh; the move-back item becomes the property "a series in A under an external identifier no rename noted in A", by any path, with a UID-only change included and "covered" said only for a return under a new event identifier through one of the noting writes. The CHANGELOG #537 entry says the same.
- The #537 gate's stale-read run: its own calendars, every step written out, the refresh flag fixed before the undo, every read with its process, calendar, range and fields, results decided by title and `is_recurring`, and what may be written into public text.
- Comments only under `Sources/` (`seriesHoldsSlot`, `slotHolders`, `restoreCalendar`, `eventCalendarsForRestore`), two test messages, archived #537 `tasks.md` (entry 1.5, a dated correction note, the round-label convention), the #658 proposal sentence on what is compared with what.
- Tests: `maxRenames == 512`; a one-off event's output has no `is_recurring`; pins for the run's decisive sentences, for the superseded #537 and #658 deltas, and negative pins scoped to the #537 entry and the rename requirement.

## Non-Goals

- Any change to what the binary does.
- Running the release gate on a device.
- Rewriting the archived spec deltas of #537 and #658: each keeps the text decided then, and this change's delta supersedes both.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the refresh parenthesis and the move-back item of the rename requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift` (comments), `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesRenameTests.swift`, `Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, `Tests/CheICalMCPTests/OccurrenceOriginWiringTests.swift`, `Tests/CheICalMCPTests/SeriesRenameWiringTests.swift`, `Tests/CheICalMCPTests/RecurrenceReadFormatTests.swift`, `openspec/changes/archive/2026-12-05-idd-537-series-rename-guard/tasks.md`, `openspec/changes/archive/2026-12-06-idd-658-series-rename-guard-texts/proposal.md`
