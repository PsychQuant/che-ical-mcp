---
name: troubleshoot-tcc
description: Diagnose and fix macOS TCC (Calendar/Reminders) permission issues for che-ical-mcp. Use when user reports calendar tools failing silently, "permission denied" errors, missing TCC dialog after reinstall/upgrade, or asks "為什麼 calendar 不能用". Locates the failing install's binary, reads what the server printed at start-up, and follows the grant-attribution reference for whose access macOS looks at and what to do about it.
allowed-tools:
  - Bash
  - Read
---

# Troubleshoot TCC permissions for che-ical-mcp

This skill is the **first thing to try** when calendar / reminder tools fail. Most "calendar tools don't work" reports are TCC (Transparency, Consent & Control) state issues rather than code bugs.

Which grant macOS checks, and what to click or switch on: [grant-attribution](references/grant-attribution.md).

Read that file before doing anything in System Settings. This skill only finds the facts it needs (which install fails, where its binary is, what it printed) and then follows its tables. It draws no conclusion of its own about whose access counts.

## When to invoke

User-reported symptoms that map to TCC issues:
- "Calendar 工具沒回應 / 失敗 / permission denied"
- "重新安裝 / 升級 mcpb 後不能用"
- "TCC 對話框沒彈出來"
- 收到 `accessDenied` / `insufficientAccess` / `unknownAuthState` error
- Tool calls return blank results despite valid arguments
- A change made in System Settings → Privacy & Security made no difference

## Diagnostic flow (5 steps)

### Step 1: Identify the failing host + locate its binary

Each server starts a binary of its own, and one client can have more than one (the `.mcpb` and one written into its configuration by hand). When the user has not said which client fails, or when that client has more than one, ask; run nothing for the others.

Use no other `CheICalMCP` that a search may find: an older copy has a record of its own.

### Step 2: Read what the failing server printed at start-up

Find the server's stderr and read the lines of one start. Where the stderr is, and how to tell one start from the next, is in [section 3 of the reference](references/grant-attribution.md#3-reading-the-servers-stderr).

For a server started by Claude Code, read [section 2 of the reference](references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) first: this repository does not record where that stderr is kept.

`--print-tcc-path` (v1.9.0+) prints the binary's path, its bundle identifier, the Calendar and Reminders status and a `TCC attribution` line. Run it for the server named in Step 1, with the whole path in the command:

| The failing server | Command |
|---|---|
| Claude Desktop, from the `.mcpb` | `"$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path` |
| Claude Code, from the plugin | `"$HOME/bin/CheICalMCP" --print-tcc-path` |
| Written into a client's configuration by hand | Ask the user for the whole path, from `/` on, of the `CheICalMCP` file that this server starts: the configuration's `command` can be a program that starts it. Put that path in single quotes, with each `'` in it written as `'\''`, then `--print-tcc-path` |

First run `ls -l` on that path. Only when `ls` says that there is no such file is the server not installed at that place: send the user to https://github.com/PsychQuant/che-ical-mcp/releases/latest (macOS 14: https://github.com/PsychQuant/che-ical-mcp/releases/tag/v1.25.0). When the file is there, run the command. Its output starts with `CheICalMCP TCC diagnostic info` and gives the path it ran from under `Binary path`. When it does not, read no status from it and report what the shell printed: the run failed, or the file is another program.

It reports its own start, in the place it is run from, which is not always what the server sees; section 2 of the reference says why its output alone does not show that. The status lines read:

| Output line | Meaning |
|---|---|
| `Calendar: fullAccess (granted)` | Access is granted in the context this command ran in |
| `Calendar: notDetermined` | That context was never asked |
| `Calendar: denied` | Refused in that context |
| `Calendar: writeOnly` | Partial access (macOS 14+) |
| `Calendar: restricted` | A policy (Screen Time or a configuration profile); outside this binary's control |

The same holds for the `Reminders` line.

### Step 3: Match the start against the reference's table and do what the row says

Take the first row of [the table in section 3](references/grant-attribution.md#3-reading-the-servers-stderr) that matches the lines read in Step 2. The row says what those lines establish and what to do. When it says the lines do not tell, do what it says: collect and report, and change nothing in System Settings.

### Step 4: A code requirement the binary no longer satisfies (#154)

When the banner prints a `[drift] TCC.db … entry pins a code requirement this binary no longer satisfies` line, read what section 3 of the reference says about `TCC.db` lines: the line may be about another install's record, so change nothing in System Settings from it. Collect what section 2 of the reference lists and report it.

> **Never `tccutil reset <service> com.checheng.CheICalMCP`: it fails with `OSStatus error -10814` for this bare binary, which has no LaunchServices registration** (#357).

### Step 5: Give CheICalMCP its own access with `--setup`

Only when Step 3's row sends you here. [Section 4 of the reference](references/grant-attribution.md#4-giving-cheicalmcp-its-own-access) says what to read before pressing anything in the setup window, and what each line it prints means.

The command is the path that Step 2's output gave under `Binary path`, in single quotes, then `--setup`. (`$HOME` can be another folder in another shell.)

Where there is no login session at the screen (a launchd daemon, or an SSH session without one), `--setup` reports each entity's status and requests nothing. Tell the user to run it in `Terminal.app` on the Mac itself.

## Checklists per install

They are in [section 5 of the reference](references/grant-attribution.md#5-checklists): Claude Desktop (`.mcpb`), Claude Code (plugin), launchd and `--cli` jobs, and SSH. For v1.22.0 and earlier, see [section 6](references/grant-attribution.md#6-v1220-and-earlier).

After any change, restart the client (for Claude Desktop, quit with Cmd+Q; closing the window is not enough) and read the new start as in Step 2.

## Verifying the fix worked

Once something about the access has changed, call the tool that failed once more, with the same arguments, unless that call was already made after the change, by the user or by you. When it works, stop: a second call would write a second time. No call of a tool that did not fail is needed. A record in the TCC database and the lines of `--print-tcc-path` are no proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). When the call is still refused, do not go through the steps again: collect and report as step 5 of the plugin's rule on access errors says.

## Why not just retry the failing tool?

Pre-v1.9.0 binary cached the granted state in `hasCalendarAccess` / `hasReminderAccess` flags for process lifetime. After v1.9.0 the cache is removed — every tool call freshly reads `EKEventStore.authorizationStatus(for:)`, so TCC state changes surface immediately. The error you see is the current state for the calling context, not a stale cached signal — fix the TCC state, retry the tool.

## When this is NOT a TCC issue

If the reference's table says access is in place for the failing server but tools still fail with `accessDenied` or other errors:
- file an issue at https://github.com/PsychQuant/che-ical-mcp/issues
- Include what [section 2 of the reference](references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) lists, the full error message, and the failing tool name with its arguments

## References

- [grant-attribution](references/grant-attribution.md): whose access macOS looks at, the tables for the server's stderr and for `--setup`, the checklists
- mcpb/README.md (v1.8.1+): user-facing setup guide
- Issue #108: full diagnosis of the cache anti-pattern + cdhash invalidation hypothesis (falsified) + corrected root cause
- Issue #109: `--print-tcc-path` diagnostic flag (closed in v1.9.0)
- Issue #168: the context-dependence of `--print-tcc-path`
- Issue #170: Claude Code updates rotate the path of its versioned binary
- Issue #343: the start-up re-exec
- Apple TN3153: per-call `authorizationStatus(for:)` recommended pattern
