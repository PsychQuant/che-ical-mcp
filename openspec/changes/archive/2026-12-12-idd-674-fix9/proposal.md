## Why

A scoped cross-model review of `idd-674-fix8` (2026-12-12) found that the symbolic-link check on a raw file's path applied only inside a git work tree, and that the report test did not tie "`raw/` holds the source verbatim" to a reading whose raw source was written.

## What Changes

- Modify "The archived source is kept as a snapshot in the project folder": every path a reading's raw file is written to is checked for symbolic links before the first is written, inside a git work tree or not; the report Example ties the statement to a written raw source.
- `plugin/skills/archive-event/SKILL.md` and the doc tests follow.

## Non-Goals

- The items tracked in #675.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the symbolic-link check on the raw path, and the report on the raw source

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`, `Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
