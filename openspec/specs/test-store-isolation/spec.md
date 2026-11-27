# test-store-isolation Specification

## Purpose

Which tests may not reach a live Calendar or Reminders store (#575).

## Requirements

### Requirement: The dispatch round-trip tests reach no live store

The tests that dispatch every declared tool SHALL build the server with a test double for every source and a fresh undo history, so that a full local run queries no Calendar or Reminders store whatever access the test process has. They SHALL still fail when a declared tool is not dispatched, and when `cleanup_completed_reminders` is not dispatched.

#### Scenario: A local run with Calendar access granted

- **WHEN** the suite runs on a Mac where the test process has Calendar and Reminders access
- **THEN** `DispatchRoundTripTests` dispatches every declared tool through the double, which records `listCalendarValues` and `listCompletedReminderIdentifiers`, and no call reaches `EventKitManager.shared`

---
### Requirement: No test reaches the live store or the shared undo history

Under XCTest, a DEBUG build SHALL stop the test process at each use of `EventKitManager.shared`, `CalendarUndoManager.shared`, `LiveAuthorizationStatusSource`, any manager's `eventStore` (`EventKitManager.forTesting` managers included), each use of the write stores, `NewObjectSave`'s fresh store, `SetupRunner.requestBoth`, and each member of the stores the tests build items and lookups on (`SharedTestStore.store`, `GuardedRaisingEventStore`) that reads, writes, commits or refreshes the store or asks for access. A binary a test launches SHALL get `CHE_ICAL_DENY_LIVE_STORE=1`; in a DEBUG build that child SHALL stop at the store and access-request checks and answer access denied before reading the authorization status. Release builds SHALL carry no check. Tests SHALL build the server with `TestServer.make`, which gives every source they leave out a double and an undo history of the server's own. No test SHALL opt out: `LiveStoreGuard.allowingLiveStore` is called only by its own scope test.

#### Scenario: A test builds the server with a source left at its default

- **WHEN** a test builds `CheICalMCPServer` with a source at `EventKitManager.shared`, or with the undo history at `CalendarUndoManager.shared`
- **THEN** the test process stops with the guard's message and the call stack, before any store is read

#### Scenario: A test launches the binary

- **WHEN** a test launches the binary and sends it a tool call
- **THEN** the child answers access denied without reading the status, and any store touch stops it
