## Problem

A store call that runs before the access gate (`ensureCalendarAccess` / `ensureReminderAccess`) runs without access in production: it reads nothing, or a stale view, and can answer "not found" or an empty result instead of access denied (PsychQuant/che-ical-mcp#602). PR #603 found one such refresh in `undoSeriesUpdate`. An audit of `main` (Diagnosis on #602) found no other, but nothing keeps a new one out.

## Root Cause

The gate's place is decided per function; no test drives the access surface with access refused while the store is watched.

## Proposed Solution

`AccessGateOrderDispatchTests`: a `forTesting` manager whose probe withholds access behind every source, marked stale before each call. Every declared tool on the argument cases it lists, with both entities refused under three statuses and with only the entity each call reads refused; fixtures of every `UndoOperation` case through each undo and redo entry, the server's `undo` and `redo` tools included, with both entities refused and, for a fixture that reads one entity, with only that entity refused. The #600 guard stops the process at any store use before the first gate a call reaches. The delete-undo arms run on a store whose `restoreCalendar` is the manager's own and whose other members stop the process; the dispatch to production's `EventKitSeriesExceptionsStore` and `delete_reminder` (handler and manager) are pinned from the source.

## Non-Goals

Production changes (none needed). Branches after the gate; production's `EventKitSeriesExceptionsStore` at run time (its dispatch is pinned); an item's own `refresh()`; state a manager keeps between calls; argument cases not listed; undo batches holding both entities with only one refused; redo through the `redo` tool for fixtures other than the three completions.

## Impact

- Affected specs: `test-store-isolation`.
- Affected code: `Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift` only.
