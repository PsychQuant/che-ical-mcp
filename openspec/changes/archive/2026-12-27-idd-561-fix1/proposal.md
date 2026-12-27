## Problem

The first version removed on their own only the edited occurrences that start before the earliest unedited one. Verify round 1 of #561 found, and a check on iCloud confirmed, that an occurrence moved later on its own before the whole series was moved earlier is still left behind. When the series could not be listed again, the delete fell back to the old removal and could answer `deleted` with an occurrence left.

## Root Cause

The start an occurrence shows does not tell the day it has in the series now, and nothing EventKit gives does.

## Proposed Solution

Remove every listed edited occurrence of the series on its own. When the series can no longer be found or listed, remove nothing and fail.

## Non-Goals

- The undo of a series without a time zone that restores from the rules alone (#539).

## Success Criteria

- On iCloud, no shape of the issue or of the verify round leaves an occurrence.

## Impact

- Affected specs: `whole-series-delete`
- Affected code: Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift, CHANGELOG.md
