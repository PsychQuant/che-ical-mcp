## Problem

On a series whose first occurrence was deleted, a delete of the whole series answers `deleted` but can leave an occurrence that was edited on its own (#561). The undo of that delete then puts two events on its day.

## Root Cause

The delete removes the earliest unedited occurrence left and everything after it. An edited occurrence keeps, in its identifier, the slot it had before the whole series was moved, so the check for an edited occurrence before that point does not see it.

## Proposed Solution

Remove the edited occurrences that start before that point in the same save.

## Non-Goals

- Telling a stale identifier from an occurrence that was only moved earlier: a whole-series delete removes both.
- A delete with span `future`, which names a day and does not promise the whole series.
- The undo of a series without a time zone that restores from the rules alone (#539).

## Success Criteria

- On iCloud, both shapes measured in the issue leave nothing behind, in the single delete and in the batch.

## Impact

- Affected specs: `whole-series-delete` (new)
- Affected code: Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift, CHANGELOG.md
