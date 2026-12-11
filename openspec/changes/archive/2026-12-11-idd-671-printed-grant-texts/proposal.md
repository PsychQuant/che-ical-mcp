## Why

The texts the binary prints or returns about missing Calendar or Reminders access told the reader what to click, which entry to switch on, which variable to remove and which client to restart, and several said whose grant macOS checks. The run that prints them does not establish most of that: the code-requirement check reads records of every install, a status read by the server can be a host's, and a `--setup` run can record its grant for a host. #672 moved that guidance into one source whose tables are checked against the code. The binary's own texts still carried their copies (#671), among them the non-interactive answer that said running `--setup` triggers the dialog (#649) and the cause list printed under a Claude Code host (#661 item 3).

## What Changes

- An access-denied response has one shape for every branch: the status this server read, one line naming the process macOS checks by this call's own lookup, the session facts it detected, this server's own `--setup` command (none when a policy restricts access), and a last line `What to do:` with the URL of section 3 of the source. The insufficient-access and unknown-state responses follow the same rule.
- The banner follows each line about missing access, a record another install made, a code requirement this binary no longer satisfies or a host macOS checks with that `What to do:` line. The lines for another install's record and for a host give no `--setup` command.
- `--setup`: both pairs of opening lines link to section 4 of the source; the lines after the status say each entity's state and end with the link. The window shows one sentence that follows the run's own target line, its rows say the state only, and its path label is `This binary:`.
- `--print-tcc-path` and `--help` follow the same rule.
- One constant in the code holds the URL. A test holds its two anchors to headings of the source, and a scan of the string literals of the sources that hold these texts fails on a step that is not on a list of allowed literals with reasons.
- `README.md` and `mcpb/README.md` no longer repeat the switch sentence the banner used to print; they point to the source.
- The maintainer chose this scope on 2026-12-11 (the whole issue before the release, #649 and #661 item 3 folded in).

## Non-Goals

- The `--setup` target line and the kept-host and restricted-host lines keep their text: the source's rows quote them and say what they tell.
- What System Settings shows, and what a Grant click does for a row in each state on a device: not measured here.
- The stale-process step of the banner (end the older processes, restart the client) stays; the source says it does not depend on which process macOS checks.
- A step phrased outside the scan's patterns, or built from pieces at run time, is not seen by the scan.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`: the opening lines, the lines after the status, the access-denied response, the banner's steps and the window's texts.
- `grant-guidance-single-source`: the binary's printed texts link to the source and hold no step.

## Impact

- `Sources/CheICalMCP`: new `GrantGuidance.swift`; `EventKit/EventKitManager.swift`, `EventKit/ResponsibleProcessSource.swift`, `EventKit/TCCDriftDetector.swift`, `SetupRunner.swift`, `SetupWindow.swift`, `main.swift`, `Version.swift`.
- Printed and returned texts change. Anything that matches on the old wording (a log filter, a script reading the banner) has to follow.
- Tests: `PrintedGrantTextsTests` (new); the tests that pinned the old texts keep their names and hold the new ones.
- Documents: `mcpb/README.md`, `README.md`, the `--setup` release gate in `.claude/rules/mcp-binary-version-testing.md` (a new step 7 for the window's sentence), the changelogs.
