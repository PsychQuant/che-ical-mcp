## ADDED Requirements

### Requirement: The driven tool and undo or redo entry points check access before they use the store

A test SHALL drive, on a manager whose probe withholds access and that is marked stale first: every declared tool except `delete_reminder`, `undo`, `redo` and `undo_history`, on the argument cases it lists, with both entities refused (denied, write-only, not determined) and again with only the entity each call reads refused (both directions for an entry that reads calendars and lists); and fixtures of every `UndoOperation` case through undo, undo with `keep_later_edits`, undo with `restore_available`, redo, and the server's `undo` and `redo` tools. On these cases each call SHALL answer the access gate's error of the refused entity, the refusal its record answers before any lookup, or redo's no-write instruction, and SHALL use the manager's store only after the first gate it reaches. `delete_reminder`, which reaches the live manager, SHALL be pinned from the source: its handler uses the manager only for the call, and the call opens with the Reminders gate. A declared tool without a case, or an `UndoOperation` case without a fixture, SHALL fail the test. Not covered: production's `EventKitSeriesExceptionsStore`, an item's own `refresh()`, state a manager keeps between calls, argument cases not listed, and branches after the gate.

#### Scenario: A store use is added before a gate

- **WHEN** a driven tool, undo arm or redo arm reads, refreshes or writes the store before its access check
- **THEN** the test process stops at the #600 guard with the call stack

#### Scenario: A second gate is removed

- **WHEN** an entry that reads calendars and reminder lists loses one of its two access checks
- **THEN** the call with only that entity refused reaches the store, and the test process stops at the #600 guard

#### Scenario: A tool or record kind is added

- **WHEN** a declared tool has no case and no listed reason, or an `UndoOperation` case has no fixture
- **THEN** `testEveryDeclaredToolHasACaseHere` or `testEveryRecordKindHasAFixture` fails (a new `UndoOperation` case does not compile until `recordKind` names it)
