## Why

A scoped cross-model review of `idd-674-fix7` (2026-12-12) found four gaps in its sentences: a raw file reached through a symbolic link below `raw/<n>/` could write into a tracked file; a `.gitignore` that is a symbolic link was checked only after it had been appended to; the field table still defined `applied` for the whole run; the report said `raw/` holds the source verbatim even when no raw source was written.

## What Changes

- Modify "The archived source is kept as a snapshot in the project folder": no part of a raw file's path below the folder may be a symbolic link; a `.gitignore` that is a symbolic link is neither read nor written; the report says `raw/` holds the source only when it was written, and why otherwise.
- `plugin/skills/archive-event/SKILL.md` (the field table's `applied` included) and the doc tests follow.

## Non-Goals

- The items tracked in #675.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: symbolic links on the raw path and the `.gitignore`, and the report on the raw source

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`, `Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
