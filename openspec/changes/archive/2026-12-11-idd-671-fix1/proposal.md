## Why

A cross-model review of the #671 branch (Codex, reading the repository, 2026-12-11) found two HIGH rows and a set of MEDIUM rows. This change holds the corrections that alter what the specs say.

## What Changes

- The setup window's model is on the main actor again (the attribute had moved to the type added above it).
- Row S4 of the reference says to do nothing while the tools work, and names `CHE_ICAL_MCP_FORCE_DISCLAIM`: with it set, removing `CHE_ICAL_MCP_DISCLAIMED` makes the next start use CheICalMCP's own access even where the host has full access.
- A tool error links to a new part of section 3, "From a tool error": its reader has the error text, not a start's stderr.
- An access-denied response gives the status as `denied` or `restricted`, says nothing about what a `--setup` run would do, names the lookup as one made when the answer was written, and gives each session fact as a detection. An app bundle named like this binary does not read as this binary. `.ics` import is offered for Calendar only. A write-only response gives the command.
- The banner: the lines for another install's record give this binary's own command again, with the link to section 4; the Reminders lines beside a restricted Calendar link to section 4; the restricted lines are followed by the link; the code-requirement line says its denial applies when that record is the one macOS checks.
- A path with a bidirectional control gets no runnable command.
- The window's sentence points to the line the run printed, not to Terminal.

## Non-Goals

- Rows the review found that were on `main` before this branch and that this change does not touch are recorded in #696.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`: the access-denied response, the banner's links and commands, the window's sentence.
- `grant-guidance-single-source`: three links, the tool-error part, what the window and `--help` hold.

## Impact

- `Sources/CheICalMCP`: `GrantGuidance.swift`, `EventKit/EventKitManager.swift`, `EventKit/TCCDriftDetector.swift`, `SetupWindow.swift`, `Version.swift`.
- The reference and its rows file; `README.md`, `README_zh-TW.md`, `mcpb/README.md`, `plugin/CLAUDE.md`, `plugin/commands/check-tcc.md`.
- Tests: `PrintedGrantTextsTests`, `AccessDeniedMessageTests` and the banner tests.
