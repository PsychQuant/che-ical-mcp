---
name: check-tcc
description: Print che-ical-mcp's current TCC permission state, binary path, and this binary's `--setup` command. Use when user says "check TCC", "permission status", "tccutil"。
allowed-tools:
  - Bash
---

# Check TCC Permission State

Run the v1.9.0+ binary's `--print-tcc-path` diagnostic, then present the output in a structured format.

## Execution

1. **Name the failing server.** Each server starts a binary of its own, and one client can have more than one (the `.mcpb` and one written into its configuration by hand). When the user has not said which client fails, or when that client has more than one, ask; run nothing for the others.

2. **Run the diagnostic** of that server, with the whole path in the command (a variable from an earlier shell may be empty or name another binary):

   | The failing server | Command |
   |---|---|
   | Claude Desktop, from the `.mcpb` | `"$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path` |
   | Claude Code, from the plugin | `"$HOME/bin/CheICalMCP" --print-tcc-path` |
   | Written into a client's configuration by hand | Ask the user for the whole path, from `/` on, of the `CheICalMCP` file that this server starts: the configuration's `command` can be a program that starts it. Put that path in single quotes, with each `'` in it written as `'\''`, then `--print-tcc-path` |

   First run `ls -l` on that path. Only when `ls` says that there is no such file is the server not installed at that place: for Claude Desktop, install the `.mcpb`; for Claude Code, the plugin downloads `~/bin/CheICalMCP` when it starts the server. Both from https://github.com/PsychQuant/che-ical-mcp/releases/latest. When the file is there, run the command. Its output starts with `CheICalMCP TCC diagnostic info` and gives the path it ran from under `Binary path`. When it does not, read no status from it and report what the shell printed: the run failed, or the file is another program.

3. **Present the output** with a quick interpretation:

   | Status | Meaning | Next step |
   |---|---|---|
   | `fullAccess (granted)` | Granted in the context this ran in | See step 4 |
   | `notDetermined` | Never asked in the context this ran in | See step 4 |
   | `denied` | Refused in the context this ran in | See step 4 |
   | `writeOnly` | Partial access | See step 4 |
   | `restricted` | System policy | Check Screen Time / MDM |

4. **Say whose status this is before suggesting anything.** The status is the one of the context this command ran in, which is not always what the failing server sees.

   Which grant macOS checks, and what to click or switch on: [grant-attribution](../skills/troubleshoot-tcc/references/grant-attribution.md).

   Section 2 of that file says why this output alone does not show what the failing server sees. To act, read one start of the failing server's stderr and follow section 3; when that stderr cannot be read, collect and report as section 2 lists. Suggest no change in System Settings from this output alone.

5. **If user wants the full troubleshooting walkthrough**, suggest the `troubleshoot-tcc` skill or paste the `mcpb/README.md` link.

## Why this command exists

v1.9.0 introduced `--print-tcc-path` to close the documentation gap from #108 Phase 1 — `.mcpb` users couldn't easily find the extracted binary path to run `--setup`. This slash command is the natural-language entry point: user says "check my calendar permissions" → command runs the flag → output is self-explanatory.

Pair with `troubleshoot-tcc` skill when the output indicates a fix is needed.
