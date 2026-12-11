## MODIFIED Requirements

### Requirement: Permission-denied responses surface the resolvable binary path and --setup command

When a tool call fails because Calendar or Reminders access is denied or write-only, and when the startup banner detects that access is not granted while it reports no host that macOS checks, the output SHALL include the resolved absolute path of the currently running binary and a copy-pasteable `'<path>' --setup` command, so a user of the Claude Desktop `.mcpb` install can authorize the correct binary identity. The path SHALL be produced by the existing binary-path resolver and SHALL be single-quoted with nothing else done to it, so a pasted command expands nothing and names the running binary. A path with control characters SHALL get no runnable command, only its escaped form and a note that no command is printed. A status that a policy restricts (`restricted`, or a host a policy restricts, #367) SHALL get no `--setup` command, because no prompt can change it. The command SHALL be given as this server's or this binary's own command and nothing more: the output SHALL NOT say that running it grants access, shows a prompt or adds an entry (#649, #671). An access-denied response SHALL say, in this order, the status this server read, the process macOS checks on one line that starts with `Process macOS checks, by a lookup made when this answer was written: ` (CheICalMCP, the host's name when it is safe to print, an app that carries this binary's name as an app that is not this binary, that the process is not named, or that the lookup failed), what this server detected about its session, each given as the detection and not as a fact about the session (`SSH_CLIENT` or `SSH_CONNECTION` in its environment; a non-interactive session by its parent, its GUI session or `CI`; a binary path inside a Claude Desktop extension folder), the command, and a last line `What to do:` with the URL of the part of section 3 of the grant-attribution reference that is about tool errors. The status SHALL be given as `denied` or `restricted` when the check carried either, and the response SHALL NOT say what a `--setup` run would do from that status, because that run may read another process's status. A response for an authorization state this build does not recognise gives no command. The banner SHALL follow each line that reports missing or restricted access, a code requirement this binary no longer satisfies, or a host that macOS checks (a restricted one included), with a `What to do:` line that holds the URL of section 3; a Reminders line printed beside a restricted Calendar, and the lines for a record another install made, SHALL instead hold the URL of section 4, which says what to read in a `--setup` run before its window is used. Neither SHALL name a control to click, an entry to switch on, a variable to remove or a client to restart, and neither SHALL say whose grant is checked beyond that lookup (#661, #671). The banner's lines for a host macOS checks SHALL give no `--setup` command, because they do not establish that a grant made by this binary is the one macOS checks; the lines for a record another install made SHALL give this binary's own command and claim nothing about it. A path that holds a bidirectional control SHALL be treated as one with a control character: no runnable command, and the control written out.

#### Scenario: Calendar tool call denied surfaces the setup command

- **WHEN** a Calendar tool call fails due to insufficient authorization
- **THEN** the error response includes the resolved absolute binary path
- **AND** the response includes a `'<resolved-path>' --setup` command line

#### Scenario: Startup banner surfaces the setup command on missing access

- **WHEN** the startup banner runs, detects Calendar access is not granted and reports no host that macOS checks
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

### Requirement: The window grants access directly and surfaces the authorization target binary

The window SHALL provide, for each entity that is not granted, a control that requests full access directly (triggering the system permission dialog when status is not yet determined), and SHALL re-read the statuses when the request returns normally. The window SHALL display the resolved absolute path of the binary being authorized and SHALL provide an action to copy that path. For each entity whose status is denied, write-only or an error, the window SHALL provide in that entity's row a control that opens that entity's own System Settings privacy pane (Calendars for Calendar, Reminders for Reminders): the fallback path after a denial, where the request API no longer re-prompts. A granted or not-yet-determined entity's row SHALL have no such control. Whether System Settings opens the Reminders pane from its link has not been checked on a device (#622). Above the rows the window SHALL show one sentence that follows the `--setup` run's own target line: that a grant made in the window is recorded for CheICalMCP when that run's lookup named this binary, that it is not recorded for CheICalMCP when the lookup named another process, and that the process could not be found when the lookup failed; the sentence SHALL name no other process and SHALL point to the line the run printed before the window opened (it does not say where that output went). A row's status text SHALL say the state only (`full access granted`, `write-only (partial)`, `denied or restricted`, `not yet determined`) and SHALL name no control to use, and the path SHALL be labelled as this binary's path, not as the binary being authorized (#671).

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
