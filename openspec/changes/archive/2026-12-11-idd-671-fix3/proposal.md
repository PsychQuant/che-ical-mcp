## Why

The third pass of the cross-model review of the #671 branch (2026-12-11) found that two scenarios still promise a pasteable `--setup` command for a binary whose path holds a control character, which the same requirement says gets none, and that the reference's instructions to restart could stop a service that still works through a host.

## What Changes

- The two scenarios hold for a path without control characters or bidirectional controls.
- The reference names a restart rule in section 1 (restart only when neither service works, or when CheICalMCP has its own full access to both), and every instruction to restart refers to it: rows S4, S6, S10 and S11, the end of section 4, the Claude Desktop checklist, and the instruction to read one start.
- What to report includes the text of a tool error.

## Non-Goals

- Instructions to restart in the documents that point to the reference (#696).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`: two scenarios.

## Impact

- The reference and its rows file; no change to `Sources/`.
- `PrintedGrantTextsTests`: the scan reads `\n` as a space and the literals inside a multi-line literal's interpolations.
