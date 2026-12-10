## Why

Verify round 6 of #660 found that the marked docs test pinned the accepted cost and the batch property only by their labels or opening clauses on some surfaces, that the split-move test did not exercise "no instruction about the copy", and that the batch property presupposed a series' member, read as covering that member itself, and left out the held answer. The maintainer asked for the missing tests and another verify round ("補測試再驗一輪"). No rule change.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: the batch property says "after its series' member was undone when the batch has one" and names its three outcomes (written back, refused, the held answer), and what `discard_id` gives up; the accepted cost as a property is attributed to the decision that kept the rule (7573437633), its examples to 7573910288 and 7575190858; a Scenario's WHEN words the second example as the occurrence at that slot edited again; the docs Example restores the batch-entry clause round 5 dropped and says the deciding halves are pinned.
- Texts: the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG, the rules, `StaleSlotCheck`'s documentation. `mcpb/manifest.json` is unchanged.
- Tests: pins on each deciding half and each property sentence; the split-move test asserts no instruction about the copy; three never-failing negative pins removed.

## Non-Goals

- Any change to the rule or the refusal's code path.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
