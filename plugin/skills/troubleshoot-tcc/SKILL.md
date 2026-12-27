---
name: troubleshoot-tcc
description: Diagnose and fix macOS TCC (Calendar/Reminders) permission issues for che-ical-mcp. Use when user reports calendar tools failing silently, "permission denied" errors, missing TCC dialog after reinstall/upgrade, or asks "為什麼 calendar 不能用". Locates the failing install's binary, reads what the server printed at start-up, and follows the grant-attribution reference for whose access macOS looks at and what to do about it.
allowed-tools:
  - Read(~/.claude/plugins/cache/*/che-ical-mcp/**)
  - Bash("$HOME/bin/CheICalMCP" --print-tcc-path)
  - Bash("$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path)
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

There are **two independent installs**, each with its own binary path. First ask: which host is failing?

```bash
# Claude Desktop (.mcpb install)
find ~/Library/Application\ Support/Claude -name CheICalMCP 2>/dev/null | head -1

# Claude Code (plugin wrapper install)
ls ~/bin/CheICalMCP 2>/dev/null
```

Expected: Desktop → a path under `local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP`; Claude Code → `~/bin/CheICalMCP`.

If the relevant one is empty → not installed. Send user to https://github.com/PsychQuant/che-ical-mcp/releases/latest (macOS 14: https://github.com/PsychQuant/che-ical-mcp/releases/tag/v1.25.0)

### Step 2: Read what the failing server printed at start-up

Find the server's stderr and read the lines of one start. Where the stderr is, and how to tell one start from the next, is in [section 3 of the reference](references/grant-attribution.md#3-reading-the-servers-stderr).

For a server started by Claude Code, read [section 2 of the reference](references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) first: this repository does not record where that stderr is kept.

`--print-tcc-path` (v1.9.0+) prints the binary's path, its bundle identifier, the Calendar and Reminders status and a `TCC attribution` line:

Claude Desktop (`.mcpb` install):

```bash
"$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path
```

Claude Code (plugin wrapper install):

```bash
"$HOME/bin/CheICalMCP" --print-tcc-path
```

Run the one line of the failing install, exactly as written; when Step 1 found the binary at another path, put that path in. When the search of Step 1 was refused, run the line all the same: a status shows that the install is at its usual place, and `no such file or directory` then leaves open where it is, so say that and do not call it not installed. Those two lines and `Read` of the plugin's installed files (at the default place of Claude Code's plugin cache) are all this skill pre-approves: for every other command and file, the search of Step 1 included, the user's own permission settings decide.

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

```bash
BINARY=<path from Step 1>
"$BINARY" --setup
```

Over SSH, or anywhere without a GUI session (a launchd daemon), no macOS prompt can appear: `--setup` reports each entity's status and requests nothing there. Tell the user to run it in `Terminal.app` on the Mac itself.

## Checklists per install

They are in [section 5 of the reference](references/grant-attribution.md#5-checklists): Claude Desktop (`.mcpb`), Claude Code (plugin), launchd and `--cli` jobs, and SSH. For v1.22.0 and earlier, see [section 6](references/grant-attribution.md#6-v1220-and-earlier).

After any change, restart the client (for Claude Desktop, quit with Cmd+Q; closing the window is not enough) and read the new start as in Step 2.

## Verifying the fix worked

```bash
# Rows for CheICalMCP
sqlite3 ~/Library/Application\ Support/com.apple.TCC/TCC.db \
  "SELECT service, client, auth_value, datetime(last_modified,'unixepoch','localtime') FROM access WHERE client LIKE '%CheICalMCP%'"

# Rows for Claude Code or Claude.app
sqlite3 ~/Library/Application\ Support/com.apple.TCC/TCC.db \
  "SELECT service, client, auth_value, datetime(last_modified,'unixepoch','localtime') FROM access WHERE client LIKE '%claude%' AND service IN ('kTCCServiceCalendar','kTCCServiceReminders')"
```

Expected: rows with `auth_value=2` (granted) and `last_modified` matching today's date.

> If sqlite3 fails with `unable to open database file`, the shell running the query lacks Full Disk Access — that's a limitation of the *querying* shell, not a signal about the Calendar/Reminders grants. Fall back to reading System Settings directly.

Then trigger a tool call to confirm:

```
list 我今天的 events
```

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
