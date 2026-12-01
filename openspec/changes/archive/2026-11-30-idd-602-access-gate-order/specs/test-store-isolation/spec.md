## ADDED Requirements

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
