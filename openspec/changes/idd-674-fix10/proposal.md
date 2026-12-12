## Why

A scoped cross-model review of `idd-674-fix9` (2026-12-12) found two wording gaps: the spec's "otherwise its `raw` SHALL be empty" could be read as following a plain `.gitignore`, and the report's notice that `raw/` holds the source verbatim was tied to a folder first made, so a folder whose first reading wrote no raw source never gave it when raw source was first written later. A third finding (a path replaced by a symbolic link between the check and the write) is recorded on #675 as a known limit.

## What Changes

- Modify "The archived source is kept as a snapshot in the project folder": `raw` is empty only when the raw source is not written for a symbolic link on its path or for git's answer; the report's notice is given for the first reading whose raw source is written to the folder.
- `plugin/skills/archive-event/SKILL.md` (Report and Secrets) and the doc test follow.

## Non-Goals

- The items tracked in #675.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: when `raw` is empty, and when the report gives the raw-source notice

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`, `Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
