## Why

After `idd-660-fix3` was archived, removing condition 2 turned six tests of #321 on `main` red: an occurrence moved 30 minutes on its own, deleted, its series deleted whole and recreated from its rules, then the occurrence's delete undone. The maintainer accepted the cost in this concrete form on 2026-12-10 (comment 7573910288 on #660), including the batch case: `delete_events_batch` of such an occurrence beside its series, undone, restores the series and stops at the occurrence's member.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: the accepted cost cites the decision and is stated in plain words for the batch case with no series move, wherever the batch undo is described; an Example for that batch; the docs Example names the surfaces that state it.
- Tests: the six tests keep their names and expect the refusal; the batch test asserts the partial result and a retry that writes nothing.
- Texts: the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the release gate state the batch case. `mcpb/manifest.json` is unchanged: it states no such batch case.

## Non-Goals

- Any change to the rule of `idd-660-fix3`.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesExceptionsUndoTests.swift`, `Tests/CheICalMCPTests/SeriesRenameTests.swift`, `Tests/CheICalMCPTests/UndoBatchRestoreTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
