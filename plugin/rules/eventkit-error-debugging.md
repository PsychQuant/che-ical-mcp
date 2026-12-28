# EventKit Error Debugging — TCC-First Rule

When **any** che-ical-mcp tool returns an EventKit-related error (`accessDenied`, `insufficientAccess`, `unknownAuthState`, or `permission denied`-flavored messages), **do not assume a code bug**. The first hypothesis must be **TCC state**, not the tool's logic.

## Why

Pre-v1.9.0 the binary cached `hasCalendarAccess` / `hasReminderAccess` for the process lifetime. After v1.9.0 the cache is removed — every tool call freshly reads `EKEventStore.authorizationStatus(for:)`. This means: when you see `accessDenied`, **the TCC state at this moment really is denied** (or notDetermined / writeOnly / restricted). The error reflects reality.

Pre-v1.9.0 you could rationalize "maybe the cache is stale, retry will work"; post-v1.9.0 retry produces the same error because TCC reality hasn't changed. Fixing TCC state is the only path forward.

## What to do

1. **Stop**. Do not retry the failing tool.
2. **Invoke the `troubleshoot-tcc` skill** or run the `/check-tcc` slash command (both wrap the v1.9.0 `--print-tcc-path` diagnostic flag).
3. Read the binary's output carefully — it self-describes the current state and the appropriate fix path.
4. Once something about the access has changed, whether the user changed it on their own or after the skill, call the original tool once more; when that call was already made after the change, by the user or under the skill, it is not made again. When it works, stop. `--print-tcc-path` cannot stand in for that call: it reports the context it runs in, which can differ from the failing server's.
5. **If the call still fails**, it can be a bug. Collect and report:
   - the full error message, the `--print-tcc-path` output, the tool's name and its arguments, with everything in them that is the user's own replaced by a placeholder (titles, names, notes, places, dates and times, identifiers and paths are examples, not the whole list)
   - show the user this text, and file it at https://github.com/PsychQuant/che-ical-mcp/issues only when the user agrees: that page is public

## What NOT to do

- ❌ Don't retry the same tool hoping the cache "refreshes" (post-v1.9.0 there is no cache)
- ❌ Don't immediately suggest user reinstall — reinstall doesn't fix TCC state, it only adds friction
- ❌ Don't blame transient errors — TCC errors are not transient
- ❌ Don't tell user to "restart Claude Desktop" as the first action — read what the server printed first (the `troubleshoot-tcc` skill)
- ❌ Don't drift into code investigation (re-reading EventKitManager.swift, etc.) until TCC state is ruled out

## When this rule does NOT apply

- Errors that aren't TCC-flavored: `calendarNotFound`, `invalidTimeRange`, `weekdayMismatch`, etc. — those are real validation / lookup issues, debug per usual.
- Build / compile errors — not a runtime TCC issue.
- Errors from non-EventKit tools.

## Reference

- `troubleshoot-tcc` skill — the diagnostic walkthrough; whose access macOS looks at and what to do are in its `references/grant-attribution.md` (#168, #343)
- `/check-tcc` — quick state read
- `mcpb/README.md` (v1.8.1+) — user-facing setup guide
- Issue #108 (closed) — full RCA + falsified cdhash hypothesis + corrected cache anti-pattern
- Apple TN3153 — per-call `authorizationStatus(for:)` recommended pattern
