# Which grant macOS checks, and what to do

This file is the one place in this repository that says whose Calendar and Reminders grant macOS checks for CheICalMCP, and what to click or switch on. Every other document points here (#672). It covers v1.23.0 and later; section 6 covers v1.21.0 and earlier.

macOS checks one process for a Calendar or Reminders request: the *responsible process* of the process that asks (measured in #343). For CheICalMCP that is either CheICalMCP itself or a host: the app or program macOS holds responsible for it, which is not always the one that started it. The grant that counts is that process's grant. Sections 3 and 4 say how to read which process it is from what the binary prints. Where the printed lines do not tell, this file says so and does not guess.

## 1. The start-up decision

Before it does anything else, the binary decides whether to re-execute itself as its own responsible process, so that macOS checks CheICalMCP's own grant. `SelfDisclaim.decide` takes the first of these that applies:

1. `CHE_ICAL_MCP_DISCLAIMED` is set: no re-exec. If another process is still responsible, it prints the `CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one` line.
2. The command is `--version`, `-v`, `--help`, `-h` or `--self-update`: no re-exec.
3. `CHE_ICAL_MCP_NO_DISCLAIM` is set: no re-exec, and no line.
4. The responsible process cannot be looked up: no re-exec, and it prints the `responsible process unavailable` line.
5. CheICalMCP is already its own responsible process: nothing to do, and no line.
6. The command is `--setup` (without `--print-tcc-path`) under a host: re-exec.
7. A policy restricts the host's Calendar or Reminders access: no re-exec, and no line (#367).
8. `CHE_ICAL_MCP_FORCE_DISCLAIM` is set: re-exec.
9. The host has full access to both Calendar and Reminders: its grant is kept, and no line.
10. Otherwise: re-exec.

A re-exec prints one `[che-ical-mcp]` line before it happens (#361). The line names the host and what was read; it does not show that the re-exec took effect.

## 2. What the printed lines cannot tell, and what to collect

- **A Claude Code server.** This repository records neither where Claude Code keeps an MCP server's stderr nor which process macOS checks for a server it starts (#671). Without the server's stderr, sections 3 and 4 cannot be applied to it. Do not switch on a host entry by guessing.
- **`--print-tcc-path`** makes its own start-up decision, from its own environment and from the host's access at that moment. Its `TCC attribution` line shows the server's check only when it runs under the same host, with the same `CHE_ICAL_MCP_*` variables as the server, and with no change to the host's access since the server started.
- **`--setup`** never shows the server's check: step 6 of section 1 applies to it before a policy or the host's access is looked at, so its line says only where a grant made in that run goes.

When a row says to collect and report, collect these and open an issue at <https://github.com/PsychQuant/che-ical-mcp/issues>:

- the server's whole stderr for one start;
- the output of `--version`, and the macOS version;
- how the client starts the server: its configuration, with every `CHE_ICAL_MCP_*` variable it sets;
- the output of `--print-tcc-path`, with a note of where it was run.

## 3. Reading the server's stderr

Where the stderr is: for Claude Desktop, `~/Library/Logs/Claude/mcp-server-macOS Calendar and Reminders.log`; for a launchd job, the file its plist names in `StandardErrorPath`; for a run in Terminal, the Terminal window.

Read the lines of one start. A server's banner begins with a `[banner] che-ical-mcp …` line, and the `[che-ical-mcp]` lines of that start are the ones printed just before it. A `--cli` run and a server with `CHE_ICAL_MCP_NO_BANNER` set print no banner, and a launchd job appends every start to one file, so there the lines of an earlier start cannot be told from the latest one: read a start you have just made, from a file you emptied first, or collect and report (section 2).

Take the first row that matches. The rows are only about which process macOS checks. A `[drift]` line the rows do not name (a path mismatch, a code requirement, stale processes) is a separate finding: follow the step printed under it as well.

<!-- rows:server -->
| Row | The server's stderr, one start | What macOS checks for the server | What to do |
|---|---|---|---|
| S1 | `[che-ical-mcp] responsible process unavailable (…)`, or `[banner] TCC attribution check skipped: …` | Not told by these lines: the lookup failed. | No entry to switch on follows from these lines. Collect what section 2 lists and report it. |
| S2 | A re-executing line (`[che-ical-mcp] re-executing so macOS checks CheICalMCP's own …` or `[che-ical-mcp] CHE_ICAL_MCP_FORCE_DISCLAIM is set: re-executing …`), then `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` | Another process, not CheICalMCP: the re-exec did not take effect (read from the code; not observed on a device). The re-executing line names the host as it was read before the attempt; `an unknown host` names none. | Unsetting variables changes nothing. Collect what section 2 lists and report it. Before switching on the named host's entry, read section 2. |
| S3 | A re-executing line, then `[che-ical-mcp] could not re-exec as its own responsible process (…)` | Another process, not CheICalMCP: the re-exec failed, for the reason in the parentheses. The re-executing line names the host as it was read before the attempt; `an unknown host` names none. | As in row S2. |
| S4 | `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` with no re-executing line before it in this start | Another process, not CheICalMCP: `CHE_ICAL_MCP_DISCLAIMED` was inherited, so nothing re-executed. The banner's `[drift]   responsible process:` line names it when that line is printed (`(no path reported)` names none). | Remove `CHE_ICAL_MCP_DISCLAIMED` from the server's environment, restart the client and read the new start. |
| S5 | No `[che-ical-mcp]` line; the banner has `[drift] EventKit access is restricted by a policy, and macOS checks a host instead of CheICalMCP (#367)` | The host its `[drift]   responsible process:` line names (`(no path reported)` names none), which a policy restricts. | Only whoever manages this Mac can lift the restriction. |
| S6 | No `[che-ical-mcp]` line; the banner has `[drift] EventKit not granted, and macOS checks a host instead of CheICalMCP (#343)` | The host its `[drift]   responsible process:` line names (`(no path reported)` names none), which has no full Calendar and Reminders access. These lines do not say why the start kept that host. | If `CHE_ICAL_MCP_NO_DISCLAIM` is set in the server's environment, remove it, restart the client and read the new start. If it is not set, collect what section 2 lists and report it. |
| S7 | The banner has `[banner] Calendar access is restricted by a policy …` | CheICalMCP: the banner's lookup named this binary (read from the code), and a policy restricts its Calendar access. | Only whoever manages this Mac can lift the restriction; `--setup` cannot change it. |
| S8 | The banner has `[banner] Calendar access not granted —` | CheICalMCP: the banner's lookup named this binary (read from the code), and its Calendar access is not granted. | Give CheICalMCP its own access: section 4. |
| S9 | A re-executing line and no other `[che-ical-mcp]` line in this start | Not told by these lines: CheICalMCP when the re-exec took effect, but the same lines are printed when the lookup after the re-exec failed (read from the code). | No entry to switch on follows from these lines. If the tools work, nothing is needed. If they fail, collect what section 2 lists and report it. |
| S10 | No `[che-ical-mcp]` line; the banner is printed and has none of the `[drift]` and `[banner]` lines of rows S1 and S5 to S8 | Not told by these lines: a server that is its own responsible process and whose Calendar access is granted, or a host that had full Calendar and Reminders access when the server started, or a lookup that was never made because access was full. | No entry to switch on follows from these lines. If the tools fail, restart the client and read the new start; if it reads the same, collect what section 2 lists and report it. |
| S11 | No `[che-ical-mcp]` line and no banner | Not told by these lines: an MCP server with `CHE_ICAL_MCP_NO_BANNER` set, or a `--cli` run, under any process. | For an MCP server, remove `CHE_ICAL_MCP_NO_BANNER` from its environment, restart the client and read the new start. For a `--cli` job, collect what section 2 lists and report it. |
<!-- /rows:server -->

## 4. Giving CheICalMCP its own access

Run the failing server's binary with `--setup` from Terminal.app, in the logged-in desktop session of the Mac. A window opens; nothing is requested until a Grant button is clicked (read from the code). Before clicking anything, find the line that starts with `Authorization target:` or `WARNING: macOS will record this grant for` (lines on stderr may come before it):

<!-- rows:setup -->
| Row | The `--setup` run's line | Where a grant made in this run goes | What to do |
|---|---|---|---|
| T1 | `Authorization target: CheICalMCP (<path>)` | CheICalMCP, as the binary at that path. | For a row the window shows as not determined, click its Grant button and allow the macOS prompt. For a row it shows as denied or write-only, use that row's Open System Settings button and switch CheICalMCP on there, or change it to full access. If both rows show granted, there is nothing to click. |
| T2 | `WARNING: macOS will record this grant for <app>, not CheICalMCP (…)` | The app named there, not CheICalMCP. | Do not click Grant. The line lists its possible causes without saying which; this run's `[che-ical-mcp]` lines on stderr tell them apart (the causes below). |
| T3 | `Authorization target: unknown (…)` | Not told: this binary could not name the process. | Do not click Grant in this run. Collect what section 2 lists and report it. |
<!-- /rows:setup -->

For row T2, this run's stderr tells the causes apart:

<!-- rows:causes -->
| Cause | This run's stderr | What it means | What to do |
|---|---|---|---|
| T2a | No `[che-ical-mcp]` line | `CHE_ICAL_MCP_NO_DISCLAIM` is set in this shell. | Unset it and run `--setup` again. |
| T2b | `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` with no `[che-ical-mcp] --setup: re-executing …` line before it | `CHE_ICAL_MCP_DISCLAIMED` was inherited by this shell (with `CHE_ICAL_MCP_NO_DISCLAIM` set as well, this is still the only line). | Unset both and run `--setup` again. |
| T2c | `[che-ical-mcp] --setup: re-executing …`, then the `CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible` line or `[che-ical-mcp] could not re-exec as its own responsible process (…)` | The re-exec failed or did not take effect (the second read from the code; not observed on a device). | Unsetting variables changes nothing, and this run cannot make CheICalMCP's grant. Collect what section 2 lists and report it. |
<!-- /rows:causes -->

After a grant is made, restart the client that starts the server (for Claude Desktop, quit it with Cmd+Q), then read the new start as in section 3.

## 5. Checklists

Each step cites a row; the row says what the lines establish.

### Claude Desktop (`.mcpb`)

1. Open the log named in section 3 and find the latest start.
2. Match it against the table of section 3.
3. Rows S7 and S8: do what the row says. Row S10 with tools that still fail: the row says what to do.
4. Any other row: do what the row says.

### Claude Code (plugin)

1. Section 2 applies: without the server's stderr the tables cannot be used. Do not switch on a host entry by guessing.
2. If you can read the server's stderr, match one start against the table of section 3 and do what the row says.
3. Otherwise collect what section 2 lists and report it.

### launchd and `--cli` jobs

1. Empty the job's stderr file, run the job once, and read the file (section 3 says why).
2. Match that start against the table of section 3. Without a banner only rows S1 to S4, S9 and S11 can match.
3. Do what the row says.

### Over SSH

1. `--setup` over SSH reports the status of each entity and requests nothing; no prompt can appear there.
2. To make a grant, section 4 has to be done at the Mac itself.

## 6. v1.21.0 and earlier

Before v1.23.0 the binary re-executed only under Claude Code (v1.22.0) or not at all (v1.21.0 and earlier), so the process macOS checks is the host whenever a host is responsible. Two kinds of entry can then appear in System Settings → Privacy & Security → Calendar and Reminders:

| Entry | Looks like | Made by |
|---|---|---|
| CheICalMCP's own | `CheICalMCP`, with a green `exec` icon | a grant made for CheICalMCP: a `--setup` run that names CheICalMCP, or Claude Desktop's first prompt |
| The host's | the host's name; for Claude Code's native install a bare version number such as `2.1.202`, which changes with every Claude Code update (#170) | a request macOS attributed to that host |

Claude Desktop starts its `.mcpb` server through its `disclaimer` helper, which makes the server its own responsible process: only the CheICalMCP entry applies there.

The tables of sections 3 and 4 describe what v1.23.0 and later print; they were not checked against these versions. There the entry that applies has to be found by observation: switch one entry off, restart the client, call a tool, and see whether it fails; then switch it back on. Change one entry at a time. Upgrading to v1.23.0 or later replaces this with sections 3 and 4.
