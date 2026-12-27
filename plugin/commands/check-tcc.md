---
name: check-tcc
description: Print che-ical-mcp's current TCC permission state, binary path, and this binary's `--setup` command. Use when user says "check TCC", "permission status", "tccutil"。
allowed-tools:
  - Bash("$HOME/bin/CheICalMCP" --print-tcc-path)
  - Bash("$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path)
---

# Check TCC Permission State

Run the v1.9.0+ binary's `--print-tcc-path` diagnostic, then present the output in a structured format.

## Execution

1. **Run the diagnostic of one install**, exactly as written: the command pre-approves the two lines below and no other. Claude Desktop (`.mcpb` install) first:

   ```bash
   "$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path
   ```

   `no such file or directory` → look for it elsewhere in Claude's folder (`find ~/Library/Application\ Support/Claude -name CheICalMCP`, not pre-approved, so the user's permission settings decide) and run the first one found with `--print-tcc-path`. When that search is refused, whether there is a Desktop install is not known: say so, and do not go on as if there were none.

   No Desktop install → Claude Code (plugin wrapper install):

   ```bash
   "$HOME/bin/CheICalMCP" --print-tcc-path
   ```

2. **Neither runs** (`no such file or directory`, or `permission denied` for the one of Claude Code) → neither install found. For Claude Desktop, install the `.mcpb`; for Claude Code, the plugin wrapper auto-downloads `~/bin/CheICalMCP` on first MCP spawn. Both from https://github.com/PsychQuant/che-ical-mcp/releases/latest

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
