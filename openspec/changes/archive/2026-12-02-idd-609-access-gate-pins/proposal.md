## Problem

Round 3 of PR #608's verify left five LOW and INFO items in `AccessGateOrderDispatchTests` (PsychQuant/che-ical-mcp#609): the production delete-undo pin stopped at the store's `restoreCalendar` call and did not read that method or the getter's closure; a new `UndoOperation` case mapped to an existing `RecordKind` would borrow that kind's fixtures; the records comment called synthetic batches tool shapes; some associated values (`RecurringUpdateKind`, `CalendarOperationKind`, `wasRecurring`) and batch member kinds had no fixture; and the `delete_reminder` handler pin did not ban `EventKitManager`.

## Root Cause

Each pin or comment claimed more than it checked. No production code is wrong.

## Proposed Solution

Pin `EventKitSeriesExceptionsStore.restoreCalendar`'s body, the getter's `restoreCalendar` closure and `init`'s assignment exactly. Read the test's own mirror switches (`recordKind`, and new ones for `RecurringUpdateKind` and `CalendarOperationKind`) and fail unless each arm maps a case to the kind of its own name; check each fixture's case name through `Mirror`. Add fixtures for every `RecurringUpdateKind` and `CalendarOperationKind`, `completeReminder` with `wasRecurring` true, and one synthetic batch per remaining member kind (a nested batch included), with checks that each kind has a fixture and every `RecordKind` is a batch member. Reword the records comment and the Not-covered text. Ban `EventKitManager` in the `delete_reminder` handler pin.

## Non-Goals

Production changes. Associated values other than those named (each fixture drives only the values it holds).

## Impact

- Affected specs: `test-store-isolation` (one MODIFIED requirement).
- Affected code: `Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift`; `CHANGELOG.md` `[Unreleased]` (#602 entry).
