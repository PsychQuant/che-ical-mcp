## Why

Verify round 5 of #660 found that the batch statement written in round 4 named a closed list of causes ("only where" the series' recreation did not keep the slot deleted) that was wrong both ways: this issue's own stale shape is refused with the slot kept deleted, and each listed cause can still end in the held answer. It also found the accepted cost pinned only by its heading on four surfaces, an instruction left in the split-move text, the second accepted-cost shape worded as the deleted occurrence being edited again, and a holder that may show elsewhere. No rule change.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: the batch case is stated by its property (a member decided by the same rule when its turn comes), with examples, never as a closed list of causes; the accepted cost is stated by its property with two examples; the split-move copy sentence states facts only; the slot's holder may show elsewhere; a record without an origin joins the not-refused list; the docs Example says each accepted-cost example is pinned.
- Code: the refusal's text (the holder, the copy sentence) and `StaleSlotCheck`'s documentation.
- Texts: the `undo`, `delete_event` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG, the release gate (its first paragraph and step 6(b)). `mcpb/manifest.json` is unchanged.

## Non-Goals

- Any change to the rule.
- The manifest's `undo` summary, which hangs the exception under "restored series" (a code-owner path; left, listed as known).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotRecreatedTests.swift`, `Tests/CheICalMCPTests/UndoBatchRestoreTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
