> Note (2026-12-07, #658): the Non-Goal "Rewriting archived spec deltas or the entries of earlier archived tasks" does not hold for #537 tasks entries 1.4 and 1.5, which this change reworded (each keeps its first wording in brackets) and which What Changes lists. The text below is as archived.

> Note (2026-12-09, #669): the third fix round (`idd-658-fix3`) replaced the refresh wording this change gave the requirement and the CHANGELOG ("when this server wrote or attempted a write …, and once more") and the stale-read run's reporting text it describes; #669 reworded the refresh wording again and replaced the reporting rule the third fix round wrote with two closed formats. The text below is as archived.

## Why

PR verify round 2 of #658 found that the stale-read run of the #537 gate claimed to isolate a path where no refresh is asked for, which it cannot observe; that the run left the actor, the whole-series move, a stop on a wrong `undo_history` record and the calendar source unstated; and that the freshness and coverage texts still said slightly more than the code ("only when this server wrote", "covered" without the cap or the walk).

## What Changes

- Spec `undo-history-discard`, requirement "The occurrence slot check follows a series this server renamed": a refresh is asked for when this server wrote or attempted a write since the last refresh, or one of its reads marked the store stale, and once more after a missed calendar read; a noted return to A is covered only while that rename is kept under the cap and the walk from the record's event identifier reaches it. The CHANGELOG #537 entry says the same.
- The #537 gate's stale-read run: the flag cleared before the move with a wait, the refresh during the undo stated as not observed, the whole-series move by the person at the Mac without AppleScript, a stop before `undo` on a wrong top record, GC's source read and compared, and only the disposable events' titles, the undo's answer and the result in public text.
- Comments only under `Sources/`; one test message and one test description; a dated note in the archived tasks of `idd-658-series-rename-guard-texts`; #537 tasks entries 1.4 and 1.5 worded to what the code does.
- Pins: the #537 delta's cap sentence and UID-alone item; the session-read sentence and step h; negative pins for the old refresh attribution in the CHANGELOG entry and the gate section, each scoped and checked to be a proper part of its file; no pin on another section's step number.

## Non-Goals

- Any change to what the binary does.
- Running the release gate on a device.
- Rewriting archived spec deltas or the entries of earlier archived tasks.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the refresh parenthesis and the coverage clause of the move-back item of the rename requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift` (comments), `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`, `Tests/CheICalMCPTests/OccurrenceOriginWiringTests.swift`, `Tests/CheICalMCPTests/RecurrenceReadFormatTests.swift`, `openspec/changes/archive/2026-12-05-idd-537-series-rename-guard/tasks.md`, `openspec/changes/archive/2026-12-06-idd-658-series-rename-guard-texts/tasks.md`
