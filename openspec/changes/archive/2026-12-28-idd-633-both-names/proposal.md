## Problem

Seven skills and commands of the plugin pre-approve calendar tools only as `mcp__che-ical-mcp__…`. The server the plugin brings has its tools as `mcp__plugin_che-ical-mcp_ical__…`, so for plugin users nothing in those lists matches and every call asks (#633).

## Root Cause

The lists were written for a server the user registered.

## Proposed Solution

List every tool that only reads or only creates under both names. Tools that change, move or delete what exists keep their one name, so the plugin pre-approves nothing more there. The exceptions were decided before: `update_event` in `archive-event` (#597) and `update_reminder` in `quota`, whose sync applies its updates without asking.

ASSUMPTION: the issue leaves open whether each file lists both names or neither; this is the default taken, recorded in the Diagnosis.

## Non-Goals

- Narrowing the unscoped `Read` and `Bash` entries (#634).

## Success Criteria

- A test compares the list of every skill and command with the specification.

## Impact

- Affected specs: plugin-tool-grants, event-source-archiving
- Affected code: plugin/skills/archive-event/SKILL.md, plugin/skills/calendar-management/SKILL.md, plugin/skills/quota/SKILL.md, plugin/commands/quick-event.md, plugin/commands/remind.md, plugin/commands/today.md, plugin/commands/week.md, plugin/rules/modules/lodging.md, Tests/CheICalMCPTests/PluginToolGrantsDocsTests.swift
