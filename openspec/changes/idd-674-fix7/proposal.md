## Why

A cross-model review of the whole #674 diff (2026-12-12) found: the `.gitignore` read-back checks the file's syntax, which has now failed twice, while what matters is whether git ignores the raw source; a folder's short name can carry a value the structured files mask; the `skipped` rule restates the modules' verdicts in other words and leaves out a stay the lodging module recognizes by its reservation number; `applied` counts writes to the run's other items; a stay's reading names the message the event reflects instead of the message read.

## What Changes

- Modify "The archived source is kept as a snapshot in the project folder": raw source is written only when git answers that it is ignored and untracked, and neither the `.gitignore` nor `raw/` is a symbolic link; the short name comes from the masked values; `skipped` follows the module's own verdict; `applied` counts only the snapshot's own item; a stay's reading names the read message's own Message-ID.
- `plugin/skills/archive-event/SKILL.md` and the doc tests follow.

## Non-Goals

- The manifest's write order on a refused write, hard links, the `partial` baseline across corrections, a screenshot `via` (filed as follow-ups).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: the raw-source check, the short name, `skipped`, `applied` and a stay's `source`

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`, `Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
