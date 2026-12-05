## Why

PR #582's round-3 verify left two device measurements of the #544 retry (#591): a same-titled older series whose first occurrence was deleted, retried at its second occurrence edited in place; and the all-day shape, measured on a +08:00 host only. They were open checkboxes on #591 only, so they would be lost when the issue is closed. Device measurements are kept in the release gate.

## What Changes

- The #544 release gate of `.claude/rules/mcp-binary-version-testing.md` gets two rows: row 13 (shape O, the deleted first occurrence, with both answers the series object's reading can give) and row 14 (shape D, rows 10 and 11 again with the Mac's system time zone set to UTC and to America/Los_Angeles; a `TZ=` on the `--cli` process alone does not count). The row count and the record line say so.
- A docs test pins the two rows and checks that the pure tests they cite exist.

## Non-Goals

- Running either row: this needs a device and a calendar grant.
- Any change to what the retry answers or writes.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: none (the release gate is in the rules file)
- Affected code: `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/ExclusionRetryGateDocsTests.swift` (new)
