## Problem

The undo of an occurrence delete (and of a split move's source, and the rule-less whole-series delete of an occurrence edited on its own) writes nothing when the series already holds the occurrence's slot (#285, #321). The check names the series by the identifiers recorded with the occurrence and those of a series an undo recreated from it (`SeriesRecreations`). A move, a calendar change or their undo that gives the series new identifiers rewrites the undo records (`replaceEventIdentifier`, #435, #484) but not that table, so after such a rename the check reads the slot as free and the undo writes a second event beside the series' occurrence (PsychQuant/che-ical-mcp#537, read from source).

## Root Cause

A same-event identifier change is recorded for the undo records but not for the table through which the check of #321 resolves every name of a series.

## Proposed Solution

At each of the five writes that move the undo records to a new identifier with `.sameEvent`, under their own condition and before the rewrite, note a rename for a series in `SeriesRecreations` (`noteRename`: old event identifier → event identifier, external identifier and calendar after the save, each without `/RID=`). Renames are kept apart from the recreation links. The check compares the holders with `main`'s names first, unchanged, then with the names the renames give (`aliases(of:)`, followed by event identifier), a renamed UID only in its own calendar (PR #655 round 1). No undo record changes.

## Non-Goals

- A series moved to another calendar and left there: the check lists only the recorded calendar (#653).
- The rewrite of a delete's undo (`.recreated`): the recreation is already noted from the record's `seriesIdentity`.
- Measuring whether a whole-series move within a Google account renames the series (release gate).
- `update_event` span `future` from the first occurrence with `calendar_name` (#551): it moves no record and notes no rename.
- Redo: every event record's redo writes nothing.

## Capabilities

### Modified Capabilities

- `undo-history-discard`: the occurrence slot check follows a series this server renamed.

## Impact

- Affected code: `SeriesExceptions.swift` (`SeriesRecreations.noteRename`), `EventKitManager+SeriesExceptions.swift` (`noteSeriesRename`), `EventKitManager.swift` (four sites), `EventKitManager+KeepLaterEdits.swift` (one site).
- Tests: `SeriesRenameTests`, `SeriesRenameWiringTests`, `SeriesRenameDocsTests`; `FakeSeriesExceptionsStore` gains `noteRename` and `renameSeries`.
- Texts: both READMEs, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md` (release gate).
