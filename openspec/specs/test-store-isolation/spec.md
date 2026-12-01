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

---
### Requirement: The driven tool and undo or redo entry points check access before they use the store

A test SHALL drive, on a manager whose probe withholds access and that is marked stale first: every declared tool except `delete_reminder`, `undo`, `redo` and `undo_history`, on the argument cases it lists, with both entities refused (denied, write-only, not determined); and fixtures of every `UndoOperation` case through undo, undo with `keep_later_edits`, undo with `restore_available`, redo, and the server's `undo` and `redo` tools, with both entities refused. On these cases each call SHALL answer the access gate's error, the refusal its record answers before any lookup, or redo's no-write instruction, and SHALL use the manager's store only after the first gate it reaches. Each listed tool call SHALL also run with only the entity it reads refused and the other granted (both directions for an entry that reads calendars and lists), and each undo or redo fixture that reads one entity with only that entity refused; these runs SHALL answer that entity's access denial. `delete_reminder`, which reaches the live manager, SHALL be pinned from the source: its handler uses no injected source and the manager only for the call, and the call opens with the Reminders gate. The manager's dispatch to production's `EventKitSeriesExceptionsStore` SHALL be pinned from the source: building it calls no store member, and the arm's first statement is the gated calendar read. A declared tool without a case, or a `RecordKind` without a fixture, SHALL fail the test. Not covered: production's `EventKitSeriesExceptionsStore` at run time, an item's own `refresh()`, state a manager keeps between calls, argument cases not listed, branches after the gate, undo batches holding both entities with only one refused, and redo through the `redo` tool for fixtures other than the three completions (the history answers the others without `executeRedo`).

#### Scenario: A store use is added before a gate

- **WHEN** a driven tool, undo arm or redo arm reads, refreshes or writes the store before its access check
- **THEN** the test process stops at the #600 guard with the call stack

#### Scenario: A tool loses its second gate

- **WHEN** a listed tool call that reads calendars and reminder lists loses one of its two access checks
- **THEN** its run with only that entity refused reaches the store, and the test process stops at the #600 guard

#### Scenario: A tool or record kind is added

- **WHEN** a declared tool has no case and no listed reason, or a `RecordKind` has no fixture
- **THEN** `testEveryDeclaredToolHasACaseHere` or `testEveryRecordKindHasAFixture` fails (a new `UndoOperation` case does not compile until `recordKind` maps it)

<!-- @trace
source: idd-602-access-gate-order
updated: 2026-11-30
code:
  - CHANGELOG.md
  - Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift
-->