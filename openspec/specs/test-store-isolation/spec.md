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

A test SHALL drive, on a manager whose probe withholds access and that is marked stale first: every declared tool except `delete_reminder`, `undo`, `redo` and `undo_history`, on the argument cases it lists, with both entities refused (denied, write-only, not determined); and fixtures of every `UndoOperation` case, every `RecurringUpdateKind` and `CalendarOperationKind`, `completeReminder` with `wasRecurring` true, and every case as the member of a batch, through undo, undo with `keep_later_edits`, undo with `restore_available`, redo, and the server's `undo` and `redo` tools, with both entities refused. On these cases each call SHALL answer the access gate's error, the refusal its record answers before any lookup, or redo's no-write instruction, and SHALL use the manager's store only after the first gate it reaches. Each listed tool call SHALL also run with only the entity it reads refused and the other granted (both directions for an entry that reads calendars and lists), and each undo or redo fixture that reads one entity with only that entity refused; these runs SHALL answer that entity's access denial. `delete_reminder`, which reaches the live manager, SHALL be pinned from the source: its handler uses no injected source, no `EventKitManager` name and the manager only for the call, and the call opens with the Reminders gate. The manager's dispatch to production's `EventKitSeriesExceptionsStore` SHALL be pinned from the source: building it calls no store member, the arm's first statement is the store's calendar read, and that read only passes the call, through the closure the getter builds, to the manager's own gated read, which the driven arms run. A declared tool without a case, a `RecordKind`, `RecurringUpdateKind` or `CalendarOperationKind` without a fixture, a `RecordKind` without a batch fixture holding it, or a mirror switch arm that maps a case to a kind of another name, SHALL fail the test. Not covered: production's `EventKitSeriesExceptionsStore` at run time, an item's own `refresh()`, state a manager keeps between calls, argument cases not listed, branches after the gate, associated values other than those named (each fixture drives only the values it holds), the two synthetic undo batches holding both entities (the deletes and the creates; no tool records either) with only one refused, and redo through the `redo` tool for fixtures other than the completions (the history answers the others without `executeRedo`).

#### Scenario: A store use is added before a gate

- **WHEN** a driven tool, undo arm or redo arm reads, refreshes or writes the store before its access check
- **THEN** the test process stops at the #600 guard with the call stack

#### Scenario: A tool loses its second gate

- **WHEN** a listed tool call that reads calendars and reminder lists loses one of its two access checks
- **THEN** its run with only that entity refused reaches the store, and the test process stops at the #600 guard

#### Scenario: A tool or record kind is added

- **WHEN** a declared tool has no case and no listed reason, or a `RecordKind` has no fixture
- **THEN** `testEveryDeclaredToolHasACaseHere` or `testEveryRecordKindHasAFixture` fails (a new `UndoOperation` case does not compile until `recordKind` maps it)

#### Scenario: A new case is mapped to an existing kind

- **WHEN** a new `UndoOperation`, `RecurringUpdateKind` or `CalendarOperationKind` case is mapped in the test's mirror switch to a kind of another name
- **THEN** `testEveryRecordKindMapsToItsOwnName` fails, so the case needs a kind, and a fixture, of its own

#### Scenario: The production calendar read gains a step

- **WHEN** a store use is added to `EventKitSeriesExceptionsStore.restoreCalendar` or to the `restoreCalendar` closure the manager builds it with
- **THEN** `testProductionDeleteUndoStoreDoesNothingBeforeTheCalendarRead` fails

<!-- @trace
source: idd-613-launch-pins
updated: 2026-12-02
code:
  - CHANGELOG.md
  - CLAUDE.md
  - Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift
  - Tests/CheICalMCPTests/Helpers/LaunchedBinary.swift
  - Tests/CheICalMCPTests/LiveStoreGuardTests.swift
-->