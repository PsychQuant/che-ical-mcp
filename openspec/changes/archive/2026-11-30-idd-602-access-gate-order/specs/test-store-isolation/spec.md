## ADDED Requirements

### Requirement: Every tool and undo or redo arm checks access before it uses the store

A test SHALL drive every declared tool, and every undo record kind through undo, undo with `keep_later_edits`, undo with `restore_available`, redo and the `undo` tool, on a manager whose probe grants no access (denied, write-only, not determined) and that is marked stale first. Each call SHALL answer the access gate's error, the refusal its record kind answers before any lookup, or redo's no-write instruction, and SHALL use the manager's store only after the gate. A declared tool without a case SHALL fail the test.

#### Scenario: A store use is added before a gate

- **WHEN** a tool, an undo arm or a redo arm reads, refreshes or writes the store before its access check
- **THEN** the test process stops at the #600 guard with the call stack

#### Scenario: A tool is added

- **WHEN** a declared tool has no case in the test and no listed reason
- **THEN** `testEveryDeclaredToolHasACaseHere` fails
