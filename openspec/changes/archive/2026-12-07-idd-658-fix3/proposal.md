> Note (2026-12-09, #669): the Non-Goal below says one archived sentence had been reworded in place before; the archives record three: the first change's proposal sentence (reworded by `idd-658-fix1` task 1.3; this change's task 1.3 put it back), and #537 tasks entries 1.4 and 1.5, each keeping its first wording in brackets, reworded in the #658 rounds as the note on #537's tasks records (1.4 on 2026-12-06 by the first change, `idd-658-series-rename-guard-texts`, and twice on 2026-12-07; 1.5 twice on 2026-12-07; `idd-658-fix1` task 1.3 and `idd-658-fix2` task 1.3 name these rewordings). #669 replaced this change's refresh wording in the requirement and the CHANGELOG (task 1.1), in the comments (task 1.2) and in the gate; and, of what What Changes and task 1.4 describe, the stale-read run's one reporting rule (now two closed formats) and the matching of answers by how they begin (now by how the answer's `message` begins). The text below is as archived.

## Why

PR verify round 3 of #658 found that the stale-read run of the #537 gate could put identifiers into the public issue and gave two conflicting reporting rules; that its step b could undo another operation; that an archived proposal of this issue had been reworded in place; that the freshness wording read as a sufficient condition and differed between adjacent comments; and that "covered" left out the place lookup a holder told by UID alone needs.

## What Changes

- Spec `undo-history-discard`, requirement "The occurrence slot check follows a series this server renamed": a refresh is asked for only when a call of this server marked the store stale since the last refresh; a noted return covers a holder told by UID alone only when, at the check, the renamed series is found in A with that external identifier. The CHANGELOG #537 entry says the same.
- The #537 gate's stale-read run: one reporting rule (title, judged result and which listed answer, never raw output); a session read of GC before step b, checks of step b's deletes and of the top record before its undo; no dependency on the #321 step; answers matched by how they begin; the one-off branch needs `is_recurring` absent.
- Comments only under `Sources/` (`seriesHoldsSlot`, `slotHolders`, `restoreCalendar`, `eventCalendarsForRestore`, `reminderListsForRestore`), one test message and one test description.
- Archived records of this issue: the first change's proposal sentence back to its archived wording with a dated note; dated notes on the `idd-658-fix1` tasks and the `idd-658-fix2` proposal; entry 1.2 added to the dated note on the first change's tasks.
- Pins: the section helper fails when no end marker follows the start; step f; the #537 delta's move-back item through its last clause.

## Non-Goals

- Any change to what the binary does.
- Running the release gate on a device.
- Rewriting archived spec deltas, or the entries of archived tasks: archived records get dated notes; the one archived sentence reworded in place before (the first change's proposal) gets its archived wording back.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the refresh parenthesis and the coverage clause of the move-back item of the rename requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift` (comments), `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, `Tests/CheICalMCPTests/OccurrenceOriginWiringTests.swift`, `Tests/CheICalMCPTests/UndoCalendarMissingTests.swift`, archived records under `openspec/changes/archive/` of `idd-658-series-rename-guard-texts`, `idd-658-fix1` and `idd-658-fix2`
