# Which grant macOS checks, and what to do

This file is the one place in this repository that says whose Calendar and Reminders grant macOS checks for CheICalMCP, and what to click or switch on. Every other document points here (#672). It covers v1.23.0 and later; section 6 covers v1.22.0 and earlier.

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

A variable counts as set when its value is not empty: `CHE_ICAL_MCP_NO_DISCLAIM=` with nothing after the sign is not set.

### What follows from the decision

- **Trade-off**: once CheICalMCP's own grant is allowed, any process that runs this binary from a context without full access of its own (another app, a script, a launchd or cron job, a Claude Code session, `--cli` included, and a host the user denied Calendar or Reminders to; not a host a policy restricts, which keeps its attribution, #367) reads Calendar and Reminders under that grant without a separate consent. v1.22.0 did this by default only under Claude Code, and for any caller that set `CHE_ICAL_MCP_FORCE_DISCLAIM`, without a notice. `CHE_ICAL_MCP_NO_DISCLAIM=1` keeps host attribution for the environment that sets it; it does not stop another process from running the binary without it. `CHE_ICAL_MCP_FORCE_DISCLAIM=1` re-execs even under a host with a grant of its own, but not under a host a policy restricts (the opt-out wins over it; a re-exec prints one stderr line (#361)).
- **A restart decides again, for both services (the restart rule)**: the decision is made once per start and covers Calendar and Reminders together. A server that started under a host with full access to both keeps that host until it is restarted, also after the host lost one of them. At the next start a host without full access to both is not kept (steps 9 and 10), and CheICalMCP's own access is then used for both services: a service that still worked through the host stops working until CheICalMCP has its own access for it. So restart only when one of these holds: neither service works now; or CheICalMCP has its own full access to both (a `--setup` run whose line is `Authorization target: CheICalMCP` shows full access granted for Calendar and for Reminders, section 4). With one service still working and CheICalMCP's own access missing or partial, do not restart: make CheICalMCP's grant for both first, or collect what section 2 lists and report it. A policy restriction (step 7), `CHE_ICAL_MCP_NO_DISCLAIM` (step 3) or an inherited `CHE_ICAL_MCP_DISCLAIMED` (step 1) keeps the host whatever access CheICalMCP has, so a grant made for CheICalMCP is then not the one used. The rule covers what a reader can check from this file. It does not cover a policy that starts to restrict the host after the server's start (step 7 then keeps the host at the next start, whatever was used before), nor a CheICalMCP record that reports full access and is refused at use (the `[drift] TCC.db … code requirement` line of section 3). Where either may apply and a service works now, do not restart: collect what section 2 lists and report it.
- **Seeing a re-exec (#361)**: every re-exec writes one line to stderr first, with the host and, except for `--setup`, which reads no status, its Calendar and Reminders status. That line is a server's own record. `--print-tcc-path` reports only its own start, in the context it runs in: when it re-executed, it adds `CHE_ICAL_MCP_DISCLAIMED says this process re-executed at start (...)`, with the reason, the two statuses and the kind of host, also when the re-exec had no effect. A parent process could set that variable with no re-exec at all, so the line is marked as not verified: only values this binary can write are accepted, and anything else reads as not known.
- **Migration from v1.22.0**: under a host other than Claude Code, a context without full access used to keep its own (missing or partial) grant and now uses CheICalMCP's; if that is not granted yet, see section 4. This holds when the re-exec takes effect, `CHE_ICAL_MCP_NO_DISCLAIM` is not set and no policy restricts the host (the steps above). Under Claude Code, v1.22.0 re-exec'd whatever the status: a version-number entry with full access to both services is now kept, and one without still uses CheICalMCP's grant, unless a policy restricts that host (step 7): then the host is kept, and access given to CheICalMCP does not help. A host other than Claude Code with full access is unaffected.
- **Not verified**: CI does not cover reading the calendar through the re-exec. On 2026-10-28 v1.22.0 read the calendar through a forced re-exec with `--cli`; a re-exec that a Claude Code worker launched through `ClaudeCode.app` triggers by itself, and server mode after the re-exec, have not been observed yet.
- **How a host is named**: the wording of `--print-tcc-path`, the banner, the access-denied message and `--setup`'s WARNING line recognises Claude Code's native install and the build inside Claude Desktop, both under your home directory, with or without its symlinks resolved; another install (Homebrew, npm) is named by its app or executable, and the re-exec applies all the same (#356).
- **A background Claude Code session can show the prompt**: on 2026-10-24 a `--setup` run that had re-executed, started from a background session, put up the dialog (#343, S1). If nobody is at the screen, a tool call that needs the prompt waits until it times out.

## 2. What the printed lines cannot tell, and what to collect

- **A Claude Code server.** This repository records neither where Claude Code keeps an MCP server's stderr nor which process macOS checks for a server it starts (#671). Without the server's stderr, the table of section 3 cannot be applied to it; a tool error alone has its own part of section 3, and section 4's table reads a `--setup` run's own lines, which that run prints. Do not switch on a host entry by guessing.
- **`--print-tcc-path`** makes its own start-up decision, from its own environment and from the host's access at that moment. Its `TCC attribution` line is a statement about that run only. It can agree with the server's check or differ from it, and its output does not show which. Do not infer the process from `ps` ancestry either: under the Claude Code daemon the parent chain does not show it (two chains that looked alike had different responsible processes on Claude Code 2.1.309, and 2.1.312 behaved differently again; #343, #344).
- **`--setup`** never shows the server's check: step 6 of section 1 applies to it before a policy or the host's access is looked at, so its line says only where a grant made in that run goes.

When a row says to collect and report, collect these and open an issue at <https://github.com/PsychQuant/che-ical-mcp/issues>:

- the server's whole stderr for one start, or a note that it cannot be read;
- the text of the tool error, when there is one;
- the output of `--version`, and the macOS version;
- how the client starts the server: its configuration, with every `CHE_ICAL_MCP_*` variable it sets;
- the output of `--print-tcc-path`, with a note of where it was run.

## 3. Reading the server's stderr

Where the stderr is: for Claude Desktop, `~/Library/Logs/Claude/mcp-server-macOS Calendar and Reminders.log`; for a launchd job, the file its plist names in `StandardErrorPath`; for a run in Terminal, the Terminal window.

Read the lines of one start. The `[che-ical-mcp]` lines of a server's start are written before its banner, which begins with a `[banner] che-ical-mcp …` line (read from the code). Other runs of the binary can write `[che-ical-mcp]` lines too, and print no banner: `--version`, `--print-tcc-path`, `--setup`, a `--cli` call, and a server with `CHE_ICAL_MCP_NO_BANNER` set. So in stderr that more than one run wrote to, a line cannot be assigned to a start. Use the table only on stderr that holds one start: empty the file, start the server or run the job once, and read it (for a server that is running with one service working, the restart rule of section 1 applies before it is started again). Where that cannot be done, collect and report (section 2).

### From a tool error

A tool error about Calendar or Reminders access ends with a link to this part. A running server wrote it, so its lines say what that server read when it answered, not what a new start will decide (section 1), and they are not a start's stderr: the table below is not for them.

- Its first line says access is **restricted**: only whoever manages this Mac can lift that.
- Its `Process macOS checks, …` line names **CheICalMCP (this binary)**: the access that is missing is CheICalMCP's own. Go to section 4.
- That line names **an app or Claude Code**, or says the process is not named: the server is checked as that process, which is missing this access. Nothing in the error says which entry to switch on for it (section 2). The restart rule of section 1 ("A restart decides again") says what a restart of the client would change, when one is safe, and in which order to move to CheICalMCP's own access. Where that is not wanted, report the error's text with what section 2 lists.
- That line says the **lookup failed**, or the error says the authorization state is **not recognised** (it has no such line): report the error's text with what section 2 lists.

An error that says access is write-only has the same line and the same cases; what is missing there is full access.

### The table for one start

Take the first row that matches. The rows are only about which process macOS checks. A `[drift] TCC.db …` line is a finding about CheICalMCP's own record in the TCC database, and a `[drift] … stale CheICalMCP process…` line is one about processes still running an older binary. Neither says which process macOS checks for this start. A `TCC.db` line is also not tied to this install: the check reads the records the database holds under CheICalMCP's name, and another install of the binary has records there too (read from the code). So this file gives no switch to change from such a line, for any row: collect what section 2 lists and report it. The step under the stale-process line (end those processes and restart the client) does not depend on which process macOS checks, but it is a restart: the restart rule of section 1 applies to it.

<!-- rows:server -->
| Row | The server's stderr, one start | What macOS checks for the server | What to do |
|---|---|---|---|
| S1 | `[che-ical-mcp] responsible process unavailable (…)`, or `[banner] TCC attribution check skipped: …`, and the banner has neither `[drift] EventKit access is restricted by a policy, and macOS checks a host instead of CheICalMCP (#367)` nor `[drift] EventKit not granted, and macOS checks a host instead of CheICalMCP (#343)` | Not told by these lines: the lookup failed. | No entry to switch on follows from these lines. Collect what section 2 lists and report it. |
| S2 | A re-executing line (`[che-ical-mcp] re-executing so macOS checks CheICalMCP's own …` or `[che-ical-mcp] CHE_ICAL_MCP_FORCE_DISCLAIM is set: re-executing …`), then `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` | Another process, not CheICalMCP: the re-exec did not take effect (read from the code; not observed on a device). The re-executing line names the host as it was read before the attempt; `an unknown host` names none. | Collect what section 2 lists and report it. No entry to switch on follows: the line names the host as it was read before the attempt, and not every host it can name has an entry in System Settings. If `CHE_ICAL_MCP_FORCE_DISCLAIM` is set, removing it makes the next start keep a host that has full access instead of trying again. |
| S3 | A re-executing line (`[che-ical-mcp] re-executing so macOS checks CheICalMCP's own …` or `[che-ical-mcp] CHE_ICAL_MCP_FORCE_DISCLAIM is set: re-executing …`), then `[che-ical-mcp] could not re-exec as its own responsible process (…)` | Another process, not CheICalMCP: the re-exec failed, for the reason in the parentheses. The re-executing line names the host as it was read before the attempt; `an unknown host` names none. | As in row S2. |
| S4 | `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` with no re-executing line (`[che-ical-mcp] re-executing so macOS checks CheICalMCP's own …` or `[che-ical-mcp] CHE_ICAL_MCP_FORCE_DISCLAIM is set: re-executing …`) before it in this start | Another process, not CheICalMCP: `CHE_ICAL_MCP_DISCLAIMED` was inherited, so nothing re-executed. The banner's `[drift]   responsible process:` line names it when that line is printed (`(no path reported)` names none). | If the tools work, nothing is needed. Removing `CHE_ICAL_MCP_DISCLAIMED` from the server's environment makes the next start decide again: do it only as the restart rule of section 1 allows, because a service that works now through the host can stop working. Otherwise collect what section 2 lists and report it. |
| S5 | The banner has `[drift] EventKit access is restricted by a policy, and macOS checks a host instead of CheICalMCP (#367)` | The host its `[drift]   responsible process:` line names (`(no path reported)` names none), which a policy restricts. | Only whoever manages this Mac can lift the restriction. |
| S6 | The banner has `[drift] EventKit not granted, and macOS checks a host instead of CheICalMCP (#343)` | The host its `[drift]   responsible process:` line names (`(no path reported)` names none), which has no full Calendar and Reminders access. These lines do not say why the start kept that host. | If `CHE_ICAL_MCP_NO_DISCLAIM` or `CHE_ICAL_MCP_DISCLAIMED` is set in the server's environment and you want CheICalMCP's own access to be used, remove both and, as the restart rule of section 1 allows (when a service works now, CheICalMCP needs its own full access to both first), restart the client and read the new start. To keep the host, that host needs full access to both Calendar and Reminders; whether System Settings has an entry for it depends on the host, so read section 2 before changing anything. If neither is set, collect what section 2 lists and report it. |
| S7 | The banner has `[banner] Calendar access is restricted by a policy …` | CheICalMCP: the banner's lookup named this binary (read from the code), and a policy restricts its Calendar access. | Only whoever manages this Mac can lift the restriction; `--setup` cannot change it. |
| S8 | The banner has `[banner] Calendar access not granted —` | CheICalMCP: the banner's lookup named this binary (read from the code), and its Calendar access is not granted. | Give CheICalMCP its own access: section 4. |
| S9 | A re-executing line (`[che-ical-mcp] re-executing so macOS checks CheICalMCP's own …` or `[che-ical-mcp] CHE_ICAL_MCP_FORCE_DISCLAIM is set: re-executing …`) and no other `[che-ical-mcp]` line in this start | Not told by these lines: CheICalMCP when the re-exec took effect, but the same lines are printed when the lookup after the re-exec failed (read from the code). | No entry to switch on follows from these lines. If the tools work, nothing is needed. If they fail, collect what section 2 lists and report it. |
| S10 | No `[che-ical-mcp]` line; the banner (`[banner] che-ical-mcp …`) is printed and has none of these: `[banner] TCC attribution check skipped: …`, the two `[drift]` lines of rows S5 and S6 (`[drift] EventKit access is restricted by a policy, and macOS checks a host instead of CheICalMCP (#367)`, `[drift] EventKit not granted, and macOS checks a host instead of CheICalMCP (#343)`), `[banner] Calendar access is restricted by a policy …`, `[banner] Calendar access not granted —` | Not told by these lines: a server that is its own responsible process and whose Calendar access is granted, or a host that had full Calendar and Reminders access when the server started, or a lookup that was never made because access was full. | No entry to switch on follows from these lines. If both services fail, restart the client and read the new start; if only one fails, the restart rule of section 1 applies first. If the new start reads the same, collect what section 2 lists and report it. |
| S11 | No `[che-ical-mcp]` line and no banner (no `[banner] che-ical-mcp …` line) | Not told by these lines: an MCP server with `CHE_ICAL_MCP_NO_BANNER` set, or a `--cli` run, under any process. | For an MCP server, remove `CHE_ICAL_MCP_NO_BANNER` from its environment, restart the client (the restart rule of section 1 applies when a service works now) and read the new start. For a `--cli` job, collect what section 2 lists and report it. |
<!-- /rows:server -->

## 4. Giving CheICalMCP its own access

Run the failing server's binary with `--setup` and no other flag from Terminal.app, in the logged-in desktop session of the Mac. A window opens; nothing is requested until a Grant button is clicked (read from the code). Before clicking anything, find the line that starts with `Authorization target:` or `WARNING: macOS will record this grant for` (lines on stderr may come before it):

<!-- rows:setup -->
| Row | The `--setup` run's line | Where a grant made in this run goes | What to do |
|---|---|---|---|
| T1 | `Authorization target: CheICalMCP (<path>)` | CheICalMCP, as the binary at that path (`(no path reported)` when macOS gave none). | For a row the window shows as not determined, click its Grant button and allow the macOS prompt. A row it shows as denied is either a refusal, which is changed in System Settings → Privacy & Security for that entity by switching CheICalMCP on, or a policy restriction, which the window shows the same way and which only whoever manages this Mac can lift. For a write-only row, change CheICalMCP to full access there. For a row that shows an error, run `--setup` again; if the error stays, collect what section 2 lists and report it. Builds with #622 give a denied, write-only or error row an Open System Settings button. System Settings can list more than one `CheICalMCP`, one for each install, and does not show their paths: when it lists more than one, this file cannot say which is this binary's, so change none and collect what section 2 lists. If both rows show granted, there is nothing to click. |
| T2 | `WARNING: macOS will record this grant for <app>, not CheICalMCP (…)` | The process named there (an app, a program's path, or `an unknown process`), not CheICalMCP. | Do not click Grant. The line lists its possible causes without saying which; this run's `[che-ical-mcp]` lines on stderr tell them apart (the causes below). |
| T3 | `Authorization target: unknown (…)` | Not told: this binary could not name the process. | Do not click Grant in this run. Collect what section 2 lists and report it. |
<!-- /rows:setup -->

For row T2, this run's stderr tells the causes apart:

<!-- rows:causes -->
| Cause | This run's stderr | What it means | What to do |
|---|---|---|---|
| T2a | No `[che-ical-mcp]` line | Either `CHE_ICAL_MCP_NO_DISCLAIM` is set in the environment this run received, or `CHE_ICAL_MCP_DISCLAIMED` was there and the lookup failed at start-up (the second read from the code). | Remove both where they are set (in a shell, `unset`; in a wrapper or launcher, there) and run `--setup` again. |
| T2b | `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` with no `[che-ical-mcp] --setup: re-executing …` line before it | `CHE_ICAL_MCP_DISCLAIMED` was in the environment this run received (with `CHE_ICAL_MCP_NO_DISCLAIM` set as well, this is still the only line). | Remove both where they are set (in a shell, `unset`; in a wrapper or launcher, there) and run `--setup` again. |
| T2c | `[che-ical-mcp] --setup: re-executing …`, then `[che-ical-mcp] CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one …` or `[che-ical-mcp] could not re-exec as its own responsible process (…)` | The re-exec failed or did not take effect (the second read from the code; not observed on a device). | Unsetting variables changes nothing, and this run cannot make CheICalMCP's grant. Collect what section 2 lists and report it. |
| T2d | `[che-ical-mcp] responsible process unavailable (…)` | The lookup failed at start-up, so nothing re-executed; the lookup made for this line then named another process (read from the code; not observed on a device). | Run `--setup` again. If the line is still there, collect what section 2 lists and report it. |
| T2e | `[che-ical-mcp] --setup: re-executing …` and no other `[che-ical-mcp]` line | A re-exec was attempted, and the lookup after it failed while the one made for this line named another process (read from the code; not observed on a device). | Run `--setup` again. If the output is the same, collect what section 2 lists and report it. |
<!-- /rows:causes -->

After the window shows full access granted for both Calendar and Reminders, restart the client that starts the server (for Claude Desktop, quit it with Cmd+Q), then read the new start as in section 3. With only one of them granted, the restart rule of section 1 applies: a restart can stop a service that works now through a host.

## 5. Checklists

Each step cites a row; the row says what the lines establish.

### Claude Desktop (`.mcpb`)

1. If one of the two services still works, the restart rule of section 1 applies before this step: do not restart until it allows. Then quit Claude Desktop (Cmd+Q), move the log named in section 3 aside, start Claude Desktop again, and read the one start in the new log.
2. Match it against the table of section 3.
3. Rows S7 and S8: do what the row says. Row S10 with tools that still fail: the row says what to do.
4. Any other row: do what the row says.

### Claude Code (plugin)

1. Section 2 applies: without the server's stderr the table of section 3 cannot be used. Do not switch on a host entry by guessing.
2. If you can read the server's stderr, match one start against the table of section 3 and do what the row says.
3. Otherwise collect what section 2 lists and report it.
4. With only a tool error: the part of section 3 named From a tool error.

### launchd and `--cli` jobs

1. Empty the job's stderr file, run the job once, and read the file (section 3 says why). For a job that keeps running with one service working, the restart rule of section 1 applies before it is started again.
2. Match that start against the table of section 3. A `--cli` run prints no banner, so only rows whose first cell needs no `[banner]` or `[drift]` line can match.
3. Do what the row says.

### Over SSH

1. In a session with no GUI login session, which is the usual case over SSH, `--setup` reports the status of each entity and requests nothing, and no prompt can appear. Whether an SSH session can be inside a GUI session was not measured.
2. To make a grant, section 4 has to be done at the Mac itself.
3. A job that was already running keeps the decision of its start (section 1): start it again only as the restart rule of section 1 allows, then read the new start or the new error.

## 6. v1.22.0 and earlier

- **v1.22.0** re-executed by default only when Claude Code was the responsible process, and under any host for `--setup` or with `CHE_ICAL_MCP_FORCE_DISCLAIM` set. Its `--print-tcc-path` prints the `TCC attribution` line and its `--setup` prints the line of section 4.
- **v1.21.0 and earlier** never re-executed, and print neither line. Whenever a host is responsible, the host is the process macOS checks.

Two kinds of entry can then appear in System Settings → Privacy & Security → Calendar and Reminders:

| Entry | Looks like | Made by |
|---|---|---|
| CheICalMCP's own | `CheICalMCP`, with a green `exec` icon | a grant made for CheICalMCP: a `--setup` run under a responsible CheICalMCP, or Claude Desktop's first prompt |
| The host's | the host's name; for Claude Code's native install a bare version number such as `2.1.202`, which changes with every Claude Code update (#170) | a request macOS attributed to that host |

Claude Desktop starts its `.mcpb` server through its `disclaimer` helper, which makes the server its own responsible process: only the CheICalMCP entry applies there.

The tables of sections 3 and 4 describe what v1.23.0 and later print; they were not checked against these versions. On v1.21.0 and earlier the entry that applies can only be found by observation, and only from a state in which the tools work: switch one entry off, restart the client, call a tool, and see whether it now fails; then switch it back on and check that it works again. Change one entry at a time. If the tools already fail, this shows nothing. Upgrading to v1.23.0 or later replaces it with sections 3 and 4.
