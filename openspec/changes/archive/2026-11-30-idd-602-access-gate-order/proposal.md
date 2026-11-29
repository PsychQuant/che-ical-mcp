## Problem

A store call that runs before the access gate (`ensureCalendarAccess` / `ensureReminderAccess`) runs without access in production: it reads nothing, or a stale view, and can answer "not found" or an empty result instead of access denied (PsychQuant/che-ical-mcp#602). PR #603 found one such refresh in `undoSeriesUpdate`. An audit of `main` (Diagnosis on #602) found no other, but nothing keeps a new one out.

## Root Cause

The gate's place is decided per function; no test drives the access surface with access refused while the store is watched.

## Proposed Solution

`AccessGateOrderDispatchTests`: one `forTesting` manager whose probe never grants access behind every source, marked stale before each call; every declared tool under three statuses, every undo record kind through each undo and redo entry. The #600 guard stops the process at any store use before the gate. The delete-undo arms run on a store whose `restoreCalendar` is the manager's own and whose other members stop the process. `delete_reminder` is pinned from the source.

## Non-Goals

Production changes (none needed). Branches after the gate.

## Impact

- Affected specs: `test-store-isolation`.
- Affected code: `Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift` only.
