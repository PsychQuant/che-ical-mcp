# setup-permission-flow Specification

## Purpose

TBD - created by archiving change 'foreground-setup-tcc'. Update Purpose after archive.

## Requirements

### Requirement: Interactive --setup presents TCC dialogs from a foreground app context

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the binary SHALL run a foreground `NSApplication` (regular activation policy with a running main run loop) that presents the setup window of "Interactive --setup presents a window showing live Calendar and Reminders status", and SHALL issue Calendar and Reminders full-access requests only from that window's grant controls (see "The window grants access directly and surfaces the authorization target binary"), so that macOS EventKit can present its system permission dialogs. On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context, because on macOS 14+ the first such request returns denied without ever presenting a dialog. The interactive run SHALL end when its window is closed. Before the window opens, the binary SHALL print that the setup window is opening, that nothing is requested until a grant control is used, and that closing the window finishes the run; it SHALL NOT print the non-interactive path's opening lines on this path. Every build of this package has AppKit and SwiftUI (the package targets macOS only): on a build without them the source SHALL NOT compile, because the setup window's entry point is a compile-time error there, so no interactive run without the window exists (#621).

#### Scenario: The interactive run opens the setup window and requests nothing on its own

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session on a build with AppKit and SwiftUI
- **THEN** the binary runs as a foreground app and presents the setup window
- **AND** it issues no full-access request until the user activates a grant control in that window
- **AND** the run ends when the user closes the window

#### Scenario: The interactive run's opening lines describe the window

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session
- **THEN** before the window opens the binary prints `CheICalMCP Setup — opening the setup window...` and a line saying that nothing is requested until a Grant button is clicked and that closing the window finishes
- **AND** it does not print the non-interactive path's opening lines, which say that the session is non-interactive and nothing is requested

#### Scenario: Framework error during a window request is sanitized

- **WHEN** an EventKit request issued from the window's grant control throws an error
- **THEN** the window shows that entity in an error state, whose text has passed through control-character sanitization, until the next re-check

#### Scenario: A build without AppKit or SwiftUI does not compile

- **GIVEN** the package's sources compiled where AppKit or SwiftUI cannot be imported
- **WHEN** the compiler reaches the setup window's entry point
- **THEN** it stops at a compile-time error that says the interactive `--setup` window needs AppKit and SwiftUI
- **AND** no binary with a headless interactive `--setup` path is produced


<!-- @trace
source: idd-625-noninteractive-lines
updated: 2026-12-04
code:
  - Sources/CheICalMCP/SetupRunner.swift
  - Tests/CheICalMCPTests/Helpers/SourcePins.swift
  - Tests/CheICalMCPTests/SetupOpeningLinesTests.swift
  - CHANGELOG.md
-->

---
### Requirement: Non-interactive --setup reports status without blocking on a dialog

When `--setup` runs in a session detected as non-interactive, the binary SHALL report each entity's authorization status headlessly and exit, and SHALL NOT enter the foreground `NSApplication` run loop or attempt a request that would block waiting for a dialog that cannot appear. Non-interactive detection for `--setup` SHALL treat `CI=1` alone as still interactive (a person in Terminal may have `CI` exported), matching the established `--setup` detection policy. Before the status lines, the binary SHALL print that the session is non-interactive and nothing is requested, that no permission dialog can appear there, and how to grant access: run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and, in the setup window, use the grant control of an entity not yet determined; for an entity that is denied or write-only, the window's settings control only opens its System Settings pane, where access is switched on or upgraded to full access unless a policy restricts it. It SHALL NOT print that it is requesting permissions or that it triggers permission dialogs, because this path issues no request (#143, #625). After the status lines, for each entity that is not granted, the binary SHALL print what to do for its state. For one not yet determined, it SHALL say only that this run was detected as non-interactive, so no dialog can appear here, and to run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and use the grant control. For one denied or restricted, it SHALL say that a denied one is switched on in its System Settings pane and that a restricted one cannot be changed there; for one write-only, to upgrade it to full access there. For a denied or write-only entity it SHALL name the app to change as the one on that run's `Authorization target:` or `WARNING: macOS will record this grant for` line, say that `Authorization target: unknown` means it could not be found, and SHALL NOT name CheICalMCP (#625).

#### Scenario: Non-interactive session skips the would-block request

- **WHEN** `--setup` runs in a non-interactive session and Calendar access is not yet determined
- **THEN** the binary prints a warning that dialogs cannot appear here
- **AND** the binary prints a skipped status for the entity rather than blocking on a dialog
- **AND** the binary exits without entering the run loop

#### Scenario: The non-interactive run's opening lines say nothing is requested

- **WHEN** `--setup` runs in a non-interactive session
- **THEN** before the status lines the binary prints `CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.`
- **AND** then `(No permission dialog can appear here. To grant access, run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac; in the window that opens, click Grant for an entity not yet decided. For one that is denied or write-only, its Open System Settings button only opens the System Settings pane, where access is switched on or upgraded to full access (unless a policy restricts it).)`
- **AND** it prints no line saying that it is requesting permissions or that it triggers permission dialogs

#### Scenario: The non-interactive run says what to do for each entity not granted

- **WHEN** `--setup` runs in a non-interactive session, Calendar access is not yet determined and Reminders access is denied
- **THEN** after the status lines the binary prints `What to do:`
- **AND** for Calendar, a line saying that nothing was requested, that this run was detected as non-interactive so no dialog can appear here, and to run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and click Grant Calendar access in the window
- **AND** for Reminders, a line saying that if it is denied, it is switched on in System Settings → Privacy & Security → Reminders for the app named on this run's `Authorization target:` or `WARNING: macOS will record this grant for` line, and that if a policy restricts it, it cannot be changed there
- **AND** no line tells the user to enable CheICalMCP

#### Scenario: Already-granted entity reports without prompting

- **WHEN** `--setup` runs in a non-interactive session and an entity already has full access
- **THEN** the binary prints `<entity> access: ✓ already granted` for that entity and issues no request for it


<!-- @trace
source: idd-625-noninteractive-lines
updated: 2026-12-04
code:
  - Sources/CheICalMCP/SetupRunner.swift
  - Tests/CheICalMCPTests/Helpers/SourcePins.swift
  - Tests/CheICalMCPTests/SetupOpeningLinesTests.swift
  - CHANGELOG.md
-->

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

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the foreground app SHALL present a window that displays the current authorization status of Calendar and Reminders. The window SHALL re-check status on a recurring interval so it reflects a newly granted permission without manual refresh. The non-interactive path SHALL NOT present a window and SHALL continue to report status headlessly and exit.

#### Scenario: Window shows current status on open

- **WHEN** a user runs `<binary> --setup` interactively on a build with AppKit and SwiftUI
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

The window SHALL provide, for each entity that is not granted, a control that requests full access directly (triggering the system permission dialog when status is not yet determined), and SHALL re-read the statuses when the request returns normally. The window SHALL display the resolved absolute path of the binary being authorized and SHALL provide an action to copy that path. For each entity whose status is denied, write-only or an error, the window SHALL provide in that entity's row a control that opens that entity's own System Settings privacy pane (Calendars for Calendar, Reminders for Reminders): the fallback path after a denial, where the request API no longer re-prompts. A granted or not-yet-determined entity's row SHALL have no such control. Whether System Settings opens the Reminders pane from its link has not been checked on a device (#622).

#### Scenario: Grant button triggers the system dialog

- **WHEN** the user activates the grant control for an entity whose status is not yet determined
- **THEN** the binary issues a full-access request for that entity, presenting the system permission dialog

#### Scenario: Window surfaces the resolved binary path

- **WHEN** the window is open
- **THEN** it displays the resolved absolute path of the running binary
- **AND** provides a control to copy that path

#### Scenario: A denied entity's row opens its own settings pane

- **WHEN** the window is open with Calendar granted and Reminders denied
- **THEN** the Reminders row has a control that opens the Reminders privacy pane of System Settings
- **AND** the Calendar row has no settings control

<!-- @trace
source: idd-621-setup-window-fallback-and-texts
updated: 2026-12-02
code:
  - mcpb/README.md
  - Tests/CheICalMCPTests/SetupWindowWiringTests.swift
  - Tests/CheICalMCPTests/SetupOpeningLinesTests.swift
  - Tests/CheICalMCPTests/SetupSettingsPaneTests.swift
  - Sources/CheICalMCP/SetupWindow.swift
  - Tests/CheICalMCPTests/SetupWindowDocsTests.swift
  - README.md
  - Sources/CheICalMCP/SetupRunner.swift
  - CHANGELOG.md
  - Sources/CheICalMCP/main.swift
  - Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift
-->