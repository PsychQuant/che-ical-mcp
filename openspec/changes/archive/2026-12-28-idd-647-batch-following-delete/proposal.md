## Problem

`delete_event` with span `future` is refused through an edited occurrence whose `/RID=` reads two ways, because that delete was measured to leave the occurrence and answer deleted (#549). The same call as a row of `delete_events_batch` is not refused (#647). Measured on iCloud on 2026-12-28, by `event_ids` and by date range: the row answers succeeded, the later occurrences are gone and the edited one stays.

## Root Cause

The batch loop removes the event of such a row without the checks of `delete_event`, and the dry run does not know them.

## Proposed Solution

One function answers what `delete_event` would refuse for a set of identifiers. The real call and both dry runs ask it before anything is removed.

ASSUMPTION: by date range a row that an earlier row already removed stays counted as removed, because that is what happened to it.

## Non-Goals

- Span `this` and span `all`.

## Success Criteria

- The dry run and the real call answer each row alike in the series model, by `event_ids` and by date range.

## Impact

- Affected specs: batch-following-delete-refusals
- Affected code: Sources/CheICalMCP/EventKit/FollowingDeleteRefusals.swift, Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Sources/CheICalMCP/EventBatchDeletionSource.swift, Sources/CheICalMCP/Server.swift, Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift
