# setup-permission-flow Specification

## Purpose

TBD - created by archiving change 'foreground-setup-tcc'. Update Purpose after archive.

## Requirements

### Requirement: Interactive --setup presents TCC dialogs from a foreground app context

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the binary SHALL run a foreground `NSApplication` (regular activation policy with a running main run loop) that presents the setup window of "Interactive --setup presents a window showing live Calendar and Reminders status", and SHALL issue Calendar and Reminders full-access requests only from that window's grant controls (see "The window grants access directly and surfaces the authorization target binary"), so that macOS EventKit can present its system permission dialogs. On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context, because on macOS 14+ the first such request returns denied without ever presenting a dialog. The interactive run SHALL end when its window is closed. Before the window opens, the binary SHALL print that the setup window is opening, that nothing is requested until a grant control is used, that the next line is to be read before the window is used, with the URL of section 4 of the grant-attribution reference, and that closing the window finishes the run; these lines SHALL NOT say what a grant control does for a row in any state (#671); it SHALL NOT print the non-interactive path's opening lines on this path. Every build of this package has AppKit and SwiftUI (the package targets macOS only): on a build without them the source SHALL NOT compile, because the setup window's entry point is a compile-time error there, so no interactive run without the window exists (#621).

#### Scenario: The interactive run opens the setup window and requests nothing on its own

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session on a build with AppKit and SwiftUI
- **THEN** the binary runs as a foreground app and presents the setup window
- **AND** it issues no full-access request until the user activates a grant control in that window
- **AND** the run ends when the user closes the window

#### Scenario: The interactive run's opening lines describe the window

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session
- **THEN** before the window opens the binary prints `CheICalMCP Setup — opening the setup window...` and then `(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access. Close the window to finish.)`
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
source: idd-671-printed-grant-texts
updated: 2026-12-11
code:
  - CHANGELOG.md
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - Tests/CheICalMCPTests/TCCDriftCsreqMismatchTests.swift
-->

---
### Requirement: Non-interactive --setup reports status without blocking on a dialog

When `--setup` runs in a session detected as non-interactive, the binary SHALL report each entity's authorization status headlessly and exit, and SHALL NOT enter the foreground `NSApplication` run loop or attempt a request that would block waiting for a dialog that cannot appear. Non-interactive detection for `--setup` SHALL treat `CI=1` alone as still interactive (a person in Terminal may have `CI` exported), matching the established `--setup` detection policy. Before the status lines, the binary SHALL print that the session is non-interactive and nothing is requested, that no permission dialog can appear there, and `What to do:` with the URL of section 4 of the grant-attribution reference. It SHALL NOT print that it is requesting permissions or that it triggers permission dialogs, because this path issues no request (#143, #625). After the status lines, when an entity is not granted, the binary SHALL print `Not granted:`, one line for each such entity that says its state and nothing to do, and a last line `What to do:` with the same URL. The line for an entity not yet determined SHALL say that nothing was requested because this run was detected as non-interactive, so no dialog can appear here. No line of this path SHALL tell the reader to click, switch on or upgrade anything, name an app whose entry is to be changed, or name CheICalMCP as the owner of the grant: what to do is in the reference, which reads it off this run's `Authorization target:` or `WARNING: macOS will record this grant for` line (#671).

#### Scenario: Non-interactive session skips the would-block request

- **WHEN** `--setup` runs in a non-interactive session and Calendar access is not yet determined
- **THEN** the binary prints a warning that dialogs cannot appear here
- **AND** the binary prints a skipped status for the entity rather than blocking on a dialog
- **AND** the binary exits without entering the run loop

#### Scenario: The non-interactive run's opening lines say nothing is requested

- **WHEN** `--setup` runs in a non-interactive session
- **THEN** before the status lines the binary prints `CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.`
- **AND** then `(No permission dialog can appear here. What to do: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)`
- **AND** it prints no line saying that it is requesting permissions or that it triggers permission dialogs

#### Scenario: The non-interactive run says the state of each entity not granted and links to the reference

- **WHEN** `--setup` runs in a non-interactive session, Calendar access is not yet determined and Reminders access is denied
- **THEN** after the status lines the binary prints `Not granted:`
- **AND** `  Calendar: not determined. Nothing was requested: this run was detected as non-interactive, so no dialog can appear here.`
- **AND** `  Reminders: denied or restricted.`
- **AND** `What to do: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access`
- **AND** no line tells the user to click, switch on or enable anything

#### Scenario: Already-granted entity reports without prompting

- **WHEN** `--setup` runs in a non-interactive session and an entity already has full access
- **THEN** the binary prints `<entity> access: ✓ already granted` for that entity and issues no request for it


<!-- @trace
source: idd-671-printed-grant-texts
updated: 2026-12-11
code:
  - CHANGELOG.md
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - Tests/CheICalMCPTests/TCCDriftCsreqMismatchTests.swift
-->

---
### Requirement: Permission-denied responses surface the resolvable binary path and --setup command

When a tool call fails because Calendar or Reminders access is denied or write-only, and when the startup banner detects that access is not granted while it reports no host that macOS checks, the output SHALL include the resolved absolute path of the currently running binary and a copy-pasteable `'<path>' --setup` command, so a user of the Claude Desktop `.mcpb` install can authorize the correct binary identity. The path SHALL be produced by the existing binary-path resolver and SHALL be single-quoted with nothing else done to it, so a pasted command expands nothing and names the running binary. A path with control characters SHALL get no runnable command, only its escaped form and a note that no command is printed. A status that a policy restricts (`restricted`, or a host a policy restricts, #367) SHALL get no `--setup` command, because no prompt can change it. The command SHALL be given as this server's or this binary's own command and nothing more: the output SHALL NOT say that running it grants access, shows a prompt or adds an entry (#649, #671). An access-denied response SHALL say, in this order, the status this server read, the process macOS checks on one line that starts with `Process macOS checks, by a lookup made when this answer was written: ` (`CheICalMCP (this binary)`; `the app` and its name when the name is safe to print, so that an app whose name only looks like this binary's does not read as this binary; an app that carries this binary's name as an app that is not this binary; Claude Code with its version; that the process is not named; or that the lookup failed), what this server detected about its session, each given as the detection and not as a fact about the session (that `SSH_CLIENT` or `SSH_CONNECTION` is set in its environment; that it treated its session as non-interactive and requested no access, with the conditions under which it does; that its path contains the folder pattern of a Claude Desktop `.mcpb` install), the command, and a last line `What to do:` with the URL of the part of section 3 of the grant-attribution reference that is about tool errors. The status SHALL be given as `denied` or `restricted` when the check carried either, and the response SHALL NOT say what a `--setup` run would do from that status, because that run may read another process's status. A response for an authorization state this build does not recognise gives no command. The banner SHALL follow each line that reports missing or restricted access, a code requirement this binary no longer satisfies, or a host that macOS checks (a restricted one included), with a `What to do:` line that holds the URL of section 3; a Reminders line printed beside a restricted Calendar SHALL instead hold the URL of section 4, which says what to read in a `--setup` run before its window is used. Neither SHALL name a control to click, an entry to switch on, a variable to remove or a client to restart, and neither SHALL say whose grant is checked beyond that lookup (#661, #671). The banner's lines for a host macOS checks and for a record another install made SHALL give no `--setup` command, because they do not establish that a grant made by this binary is the one macOS checks: a command there sent a reader to make CheICalMCP's grant while the server stayed under a host. A path that holds a bidirectional control SHALL be treated as one with a control character: no runnable command, and the control written out wherever the banner prints the path. The banner's line for a code requirement this binary no longer satisfies SHALL say that a denial is possible when that record is the one macOS checks, and SHALL NOT say what the status APIs report.

#### Scenario: Calendar tool call denied surfaces the setup command

- **WHEN** a Calendar tool call fails because access is denied or write-only, no policy restricts it, and the binary's path holds no control character or bidirectional control
- **THEN** the error response includes the resolved absolute binary path
- **AND** the response includes a `'<resolved-path>' --setup` command line

#### Scenario: Startup banner surfaces the setup command on missing access

- **WHEN** the startup banner runs, detects Calendar access is not granted, no policy restricts it, the banner reports no host that macOS checks, and the binary's path holds no control character or bidirectional control
- **THEN** the banner output includes the resolved absolute binary path and a `'<resolved-path>' --setup` command line

#### Scenario: An access-denied response names the checked process on one line and links to the reference

- **WHEN** a Calendar tool call fails due to insufficient authorization while this call's lookup names Claude Code 2.1.309
- **THEN** exactly one line of the response starts with `Process macOS checks, by a lookup made when this answer was written: ` and it ends with `Claude Code 2.1.309.`
- **AND** the last line is `What to do:` with the URL of the reference's part about tool errors
- **AND** no line tells the reader to restart a client, remove a variable, open System Settings or click anything

#### Scenario: A banner line for a host macOS checks gives the link and no command

- **WHEN** the startup banner reports that macOS checks a host that has no full access
- **THEN** the line that says which process macOS checks is followed by a `What to do:` line with the URL of section 3 of the grant-attribution reference
- **AND** the banner's lines for that signal hold no `--setup` command


<!-- @trace
source: idd-671-fix3
updated: 2026-12-11
code:
  - plugin/skills/troubleshoot-tcc/references/grant-attribution.md
  - Tests/CheICalMCPTests/PrintedGrantTextsTests.swift
  - plugin/skills/troubleshoot-tcc/references/grant-attribution.rows.json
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

The window SHALL provide, for each entity that is not granted, a control that requests full access directly (triggering the system permission dialog when status is not yet determined), and SHALL re-read the statuses when the request returns normally. The window SHALL display the resolved absolute path of the running binary and SHALL provide an action to copy that path; whose grant a request made in the window is recorded for is said by the sentence above the rows, not by the path. For each entity whose status is denied, write-only or an error, the window SHALL provide in that entity's row a control that opens that entity's own System Settings privacy pane (Calendars for Calendar, Reminders for Reminders): the fallback path after a denial, where the request API no longer re-prompts. A granted or not-yet-determined entity's row SHALL have no such control. Whether System Settings opens the Reminders pane from its link has not been checked on a device (#622). Above the rows the window SHALL show one sentence that follows the `--setup` run's own target line: that a grant made in the window is recorded for CheICalMCP when that run's lookup named this binary, that it is not recorded for CheICalMCP when the lookup named another process, and that the process could not be found when the lookup failed; the sentence SHALL name no other process and SHALL point to the line the run printed before the window opened (it does not say where that output went). A row's status text SHALL say the state only (`full access granted`, `write-only (partial)`, `denied or restricted`, `not yet determined`) and SHALL name no control to use, and the path SHALL be labelled as this binary's path, not as the binary being authorized (#671).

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

#### Scenario: The window's sentence follows the run's target line

- **WHEN** the `--setup` run printed `WARNING: macOS will record this grant for` a host
- **THEN** the window shows, above its rows, that a grant made in the window is not recorded for CheICalMCP and points to the line the run printed before the window opened
- **AND** a denied row's status text is `denied or restricted`

<!-- @trace
source: idd-671-fix2
updated: 2026-12-11
code:
  - Tests/CheICalMCPTests/PrintedGrantTextsTests.swift
  - Tests/CheICalMCPTests/AccessDeniedMessageTests.swift
-->