## Why

Verify round 4 of #660 found no new silent-loss shape in the rule, but six MEDIUM rows, most of them in the refusal's advice on whether to recreate the occurrence: one sentence told the reader to create nothing in an order where that loses the occurrence, and "create by hand, then give the entry up" was the wrong order with this server's `create_event`. It also found one more shape refused where `main` was right, and a batch statement wider than the code. The maintainer decided on 2026-12-10 (comment 7575190858 on #660) to simplify the text and widen the accepted cost by that shape; the rule is unchanged.

## What Changes

- Spec `undo-history-discard`, requirement "An occurrence's own delete is refused where the slot check cannot decide", modified: the text says only what the server knows (the start, the slot its record names, that the check cannot decide and why) and a safe procedure (look at both places; give the entry up with `discard_id` before recreating by hand), and gives no case-by-case advice. The accepted cost is a closed list of two shapes, stated on named surfaces. The batch case is stated as the code runs it. Examples for the second accepted-cost shape and for the ordinary batch order.
- Code: `StaleSlotCheck.reason` and its documentation.
- Texts: the `undo`, `delete_event` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG, the release gate. `mcpb/manifest.json` is unchanged.

## Non-Goals

- Any change to the two conditions.
- Stating the accepted cost in the `move_events_batch` description or the manifest (the requirement names the surfaces that state it).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the #660 requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/StaleSlotCheck.swift`, `Sources/CheICalMCP/Server.swift`, `README.md`, `README_zh-TW.md`, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift`, `Tests/CheICalMCPTests/StaleSlotLimitsTests.swift`, `Tests/CheICalMCPTests/StaleSlotDocsTests.swift`, `Tests/CheICalMCPTests/SeriesExceptionsUndoTests.swift`, `Tests/CheICalMCPTests/UndoBatchRestoreTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
