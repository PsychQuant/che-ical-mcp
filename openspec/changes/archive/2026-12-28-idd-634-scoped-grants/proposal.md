## Problem

Four files of the plugin pre-approve a file or shell tool with no scope (#634): `Read` in `archive-event`, whose input is text from other people; `Bash` and `Read` in `troubleshoot-tcc`; `Bash` in `check-tcc`; `Read`, `Write` and `Edit` in `quota`. A bare `Read` covers every file on the machine, a bare `Bash` every command.

## Root Cause

The entries were written before the plugin scoped its grants (#593, #597).

## Proposed Solution

Scope each entry to what its file reads or runs, or remove it. The two TCC files run the binary at its two fixed places, written out in full, so an exact entry matches.

ASSUMPTION: a source outside the working directories is no longer pre-approved in `archive-event`; that is what the issue asks for.

## Non-Goals

- `create_event` and `update_event` in `archive-event`: the maintainer kept them pre-approved (#597).
- The names of the calendar tools (#633).

## Success Criteria

- A test reads every skill and command and compares the entries with the specification.

## Impact

- Affected specs: plugin-file-and-shell-grants, event-source-archiving
- Affected code: plugin/skills/archive-event/SKILL.md, plugin/skills/troubleshoot-tcc/SKILL.md, plugin/skills/quota/SKILL.md, plugin/commands/check-tcc.md, Tests/CheICalMCPTests/PluginFileAndShellGrantsDocsTests.swift, Tests/CheICalMCPTests/ArchiveEventSkillDocsTests.swift
