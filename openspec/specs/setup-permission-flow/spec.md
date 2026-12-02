# setup-permission-flow Specification

## Purpose

TBD - created by archiving change 'foreground-setup-tcc'. Update Purpose after archive.

## Requirements

### Requirement: Interactive --setup presents TCC dialogs from a foreground app context

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the binary SHALL run a foreground `NSApplication` (regular activation policy with a running main run loop) that presents the setup window of "Interactive --setup presents a window showing live Calendar and Reminders status", and SHALL issue Calendar and Reminders full-access requests only from that window's grant controls (see "The window grants access directly and surfaces the authorization target binary"), so that macOS EventKit can present its system permission dialogs. The binary SHALL NOT issue the interactive requests from a bare CLI async context, because on macOS 14+ the first such request returns denied without ever presenting a dialog. The interactive run SHALL end when its window is closed. On a build without AppKit or SwiftUI there is no window: the interactive run SHALL fall back to a headless flow that requests Calendar and then Reminders full access, prints each entity's access line, and exits.

#### Scenario: The interactive run opens the setup window and requests nothing on its own

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session on a build with AppKit and SwiftUI
- **THEN** the binary runs as a foreground app and presents the setup window
- **AND** it issues no full-access request until the user activates a grant control in that window
- **AND** the run ends when the user closes the window

#### Scenario: Framework error during a window request is sanitized

- **WHEN** an EventKit request issued from the window's grant control throws an error
- **THEN** the window shows that entity in an error state whose text has passed through control-character sanitization

#### Scenario: Headless fallback, both granted

- **GIVEN** a build without AppKit or SwiftUI
- **WHEN** a user runs `<binary> --setup` in an interactive session and both requests return granted
- **THEN** the binary prints `Calendar access: ✓ granted` and `Reminders access: ✓ granted`
- **AND** the binary exits with status 0

#### Scenario: Headless fallback, a permission is denied

- **GIVEN** a build without AppKit or SwiftUI
- **WHEN** a user runs `<binary> --setup` in an interactive session and the Calendar request returns denied
- **THEN** the binary prints `Calendar access: ✗ denied`
- **AND** the binary prints manual-grant guidance for System Settings → Privacy & Security
- **AND** the binary exits with a non-zero status

#### Scenario: Headless fallback, framework error is sanitized

- **GIVEN** a build without AppKit or SwiftUI
- **WHEN** an EventKit request throws an error during the interactive run
- **THEN** the binary prints the entity's access line with the error text passed through control-character sanitization
- **AND** the run is treated as failed (non-zero exit)

---
### Requirement: Non-interactive --setup reports status without blocking on a dialog

When `--setup` runs in a session detected as non-interactive, the binary SHALL report each entity's authorization status headlessly and exit, and SHALL NOT enter the foreground `NSApplication` run loop or attempt a request that would block waiting for a dialog that cannot appear. Non-interactive detection for `--setup` SHALL treat `CI=1` alone as still interactive (a person in Terminal may have `CI` exported), matching the established `--setup` detection policy.

#### Scenario: Non-interactive session skips the would-block request

- **WHEN** `--setup` runs in a non-interactive session and Calendar access is not yet determined
- **THEN** the binary prints a warning that dialogs cannot appear here
- **AND** the binary prints a skipped status for the entity rather than blocking on a dialog
- **AND** the binary exits without entering the run loop

#### Scenario: Already-granted entity reports without prompting

- **WHEN** `--setup` runs in a non-interactive session, or in the headless fallback, and an entity already has full access
- **THEN** the binary prints `<entity> access: ✓ already granted` for that entity and issues no request for it

---
### Requirement: Permission-denied responses surface the resolvable binary path and --setup command

When a tool call fails because Calendar or Reminders access is insufficient, and when the startup banner detects that access is not granted, the output SHALL include the resolved absolute path of the currently running binary and a copy-pasteable `'<path>' --setup` command, so a user of the Claude Desktop `.mcpb` install can authorize the correct binary identity. The path SHALL be produced by the existing binary-path resolver and SHALL be single-quoted with nothing else done to it, so a pasted command expands nothing and names the running binary. A path with control characters SHALL get no runnable command, only its escaped form and a note that no command is printed. A status that a policy restricts (`restricted`, or a host a policy restricts, #367) SHALL get no `--setup` command, because no prompt can change it.

#### Scenario: Calendar tool call denied surfaces the setup command

- **WHEN** a Calendar tool call fails due to insufficient authorization
- **THEN** the error response includes the resolved absolute binary path
- **AND** the response includes a `'<resolved-path>' --setup` command line

#### Scenario: Startup banner surfaces the setup command on missing access

- **WHEN** the startup banner runs and detects Calendar access is not granted
- **THEN** the banner output includes the resolved absolute binary path and a `'<resolved-path>' --setup` command line

<!-- @trace
source: foreground-setup-tcc
updated: 2026-06-23
code:
  - .tmp-claude-desktop-bug-report.md
-->

---
### Requirement: Interactive --setup presents a window showing live Calendar and Reminders status

When `--setup` runs in an interactive session, the foreground app SHALL present a window that displays the current authorization status of Calendar and Reminders. The window SHALL re-check status on a recurring interval so it reflects a newly granted permission without manual refresh. The non-interactive path SHALL NOT present a window and SHALL continue to report status headlessly and exit.

#### Scenario: Window shows current status on open

- **WHEN** a user runs `<binary> --setup` interactively
- **THEN** a window opens listing Calendar and Reminders, each with its current authorization status (granted / denied / not yet determined)

#### Scenario: Window reflects a grant without manual refresh

- **WHEN** the user grants access (via the window's grant button or System Settings) while the window is open
- **THEN** the corresponding entity's status updates to granted within the recurring re-check interval
- **AND** when both Calendar and Reminders are granted the window indicates the setup is ready

#### Scenario: Non-interactive setup presents no window

- **WHEN** `--setup` runs in a session detected as non-interactive
- **THEN** no window is presented and the binary reports each entity's status and exits

---
### Requirement: The window grants access directly and surfaces the authorization target binary

The window SHALL provide, for each entity that is not granted, a control that requests full access directly (triggering the system permission dialog when status is not yet determined), and SHALL re-read the statuses when the request returns. The window SHALL display the resolved absolute path of the binary being authorized and SHALL provide actions to copy that path and to open the System Settings Calendars privacy pane (the fallback path after a denial, where the request API no longer re-prompts).

#### Scenario: Grant button triggers the system dialog

- **WHEN** the user activates the grant control for an entity whose status is not yet determined
- **THEN** the binary issues a full-access request for that entity, presenting the system permission dialog

#### Scenario: Window surfaces the resolved binary path

- **WHEN** the window is open
- **THEN** it displays the resolved absolute path of the running binary
- **AND** provides a control to copy that path and a control to open the System Settings Calendars privacy pane
