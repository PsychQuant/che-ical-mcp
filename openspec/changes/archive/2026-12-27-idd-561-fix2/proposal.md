## Problem

The removal of #561 staged removals without saving them and reset the store after a failure. This repository allows neither in the manager's store (`NewObjectSaveTests`, from #261 and #274): a staged event removal made the next save fail on a device, and a reset invalidates the objects other calls hold.

## Root Cause

Every edited occurrence was removed before the rest, so a failure in between needed a way back.

## Proposed Solution

Remove the earliest unedited occurrence and everything after it first, as before, and record the undo. Then remove each edited occurrence that is still there, each saved by itself. When one cannot be removed, say so instead of answering that the series was deleted.

## Non-Goals

- The undo of a series without a time zone that restores from the rules alone (#539).

## Success Criteria

- The shapes measured for #561 leave nothing behind, and the local CI gate passes.

## Impact

- Affected specs: `whole-series-delete`
- Affected code: Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift, CHANGELOG.md
