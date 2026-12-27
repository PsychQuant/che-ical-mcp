# plugin-file-and-shell-grants Specification

## Purpose

Which files the skills and commands of the plugin may read, and which shell commands they may run, without a question from Claude Code.

## Requirements

### Requirement: No skill or command of the plugin pre-approves a file or shell tool without a scope

In the `allowed-tools` of every skill and command of the plugin, each entry for `Read`, `Write`, `Edit` or `Bash` SHALL carry a scope that names what the file reads or runs. The bare name and a scope of `*` alone SHALL NOT be listed. The body of each file SHALL give the commands as its entries spell them. The entries SHALL be those of the example. An entry narrows what is pre-approved and SHALL NOT change what the file does: `check-tcc` SHALL diagnose one install, the Claude Desktop one when there is one (at its usual place, else the first found in Claude's folder), otherwise the Claude Code one, and SHALL NOT go on to the Claude Code one when its search for the Desktop one was refused; `troubleshoot-tcc` SHALL locate the failing install's binary, then read the failing server's start, and then run the diagnostic.

#### Scenario: A skill or command meets something it does not list

- **WHEN** a skill or command of the plugin is to read a file or run a command that none of its entries names
- **THEN** the plugin has not pre-approved it, and the user's own permission settings decide

##### Example: the file and shell entries of every file

| File, under `plugin/` | Entries |
|---|---|
| `skills/archive-event/SKILL.md` | `Read(~/.claude/plugins/cache/*/che-ical-mcp/**)`, `Read(~/.claude/.ical/config.yaml)`, `Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *)` |
| `skills/event-modules/SKILL.md` | `Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *)` |
| `skills/itinerary-check/SKILL.md` | `Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *)`, `Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/itinerary-changed.sh *)` |
| `skills/quota/SKILL.md` | `Read(~/.claude/.ical/quotas.yaml)`, `Bash(${CLAUDE_PLUGIN_ROOT}/bin/find-ical-config.sh *)`, `Bash(${CLAUDE_PLUGIN_ROOT}/bin/quota-dates.sh *)`, `Bash(${CLAUDE_PLUGIN_ROOT}/bin/quota-plan.sh *)` |
| `skills/troubleshoot-tcc/SKILL.md` | `Read(~/.claude/plugins/cache/*/che-ical-mcp/**)`, `Bash("$HOME/bin/CheICalMCP" --print-tcc-path)`, `Bash("$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path)` |
| `commands/check-tcc.md` | `Bash("$HOME/bin/CheICalMCP" --print-tcc-path)`, `Bash("$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path)` |

##### Example: the bodies spell the commands as the entries do

- **GIVEN** `skills/troubleshoot-tcc/SKILL.md` and `commands/check-tcc.md`
- **WHEN** their bodies are read
- **THEN** each has the two `--print-tcc-path` commands, each on a line of its own, exactly as its entries spell them
