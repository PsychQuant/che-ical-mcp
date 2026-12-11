## Why

The second pass of the cross-model review of the #671 branch (2026-12-11) found that guidance added in the first round could cost a reader access they had, or send a grant to a process the server does not use: a restart decides again for both services; a `--setup` command printed beside another install's record can be followed while the server stays under a host.

## What Changes

- The reference states once, in section 1, that a restart decides again for both services, and in which order to move to CheICalMCP's own access; row S4, the part for tool errors and the Claude Desktop checklist refer to it instead of telling the reader to restart.
- The banner's lines for another install's record give the link to section 3 and no command.
- The checked-process line reads `CheICalMCP (this binary)` or `the app` and a name, so a name that only looks like this binary's does not read as this binary.
- The session sentences state the detection only. The banner writes a bidirectional control out wherever it prints the path. The code-requirement line makes no statement about what the status APIs report. `--setup` writes its lines out before the window opens.
- Two scenarios are narrowed to the cases that get a command, and the window's path is described as the running binary's.

## Non-Goals

- Rows recorded in #696.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`: the checked-process line, the session sentences, the banner's commands, two scenarios, the window's path.
- `grant-guidance-single-source`: which lines hold which link.

## Impact

- `Sources/CheICalMCP`: `GrantGuidance.swift`, `EventKit/EventKitManager.swift`, `EventKit/TCCDriftDetector.swift`, `main.swift`.
- The reference and its rows file; the `--setup` release gate.
- Tests: `PrintedGrantTextsTests` (the scan reads a line character by character), `AccessDeniedMessageTests`, the banner tests.
