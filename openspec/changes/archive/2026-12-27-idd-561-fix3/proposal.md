## Problem

Verify round 2 of #561: after the first removal only edited occurrences were looked at, so an unedited one that stayed behind would still be answered as deleted; an empty listing did not stop the delete; and when an occurrence could not be removed, the undo record still held it, so an undo added a second copy.

## Root Cause

The first removal was trusted for everything but the edited occurrences, and the record was made as if all had gone.

## Proposed Solution

Look at every listed occurrence after the first removal, stop before it when nothing is listed, and leave out of the undo record what could not be removed.

## Non-Goals

- The undo of a series without a time zone that restores from the rules alone (#539).

## Success Criteria

- The shapes measured for #561 leave nothing behind. With a removal made to fail, the undo gives each occurrence once.

## Impact

- Affected specs: `whole-series-delete`
- Affected code: Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, Sources/CheICalMCP/EventKit/SeriesExceptions.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift, CHANGELOG.md
