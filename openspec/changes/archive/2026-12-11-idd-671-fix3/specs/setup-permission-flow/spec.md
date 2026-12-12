## MODIFIED Requirements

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
