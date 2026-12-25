# che-ical-mcp — Plugin Overview

macOS Calendar & Reminders MCP server with native EventKit integration. Binary shipped as `.mcpb` bundle (Claude Desktop) and via wrapper auto-download (Claude Code plugin).

## Components

### Skills (`skills/`)

- **calendar-management** — Primary guide for using the 29 MCP tools (event CRUD, reminder CRUD, batch operations, search, conflict detection, duplicate finding, --cli mode). Reference for what each tool does and when to use it.
- **troubleshoot-tcc** — TCC permission diagnostic walkthrough. Use when user reports calendar tools failing silently / permission denied / missing dialog after reinstall or upgrade. It locates the failing install's binary, reads what the server printed at start-up, and follows the tables of its `references/grant-attribution.md`.
- **quota** — Use-it-or-lose-it quotas (#327): declarations in `~/.claude/.ical/quotas.yaml` (found by `bin/find-ical-config.sh --quotas`, no walk-up), dates from `bin/quota-dates.sh`, what to write from `bin/quota-plan.sh`. v1 is per-period only: one one-off reminder per period with `Period: <key>`, records written down as `Record: <key>`, notes ending in `quota-module: <id>`. Operations: declare, update (labels in place; a changed schedule replaces the open reminders), retire (asks first), list, sync (creates the next 90 days).

- **itinerary-check** — Compare the calendar with what just changed about a trip (registration, payment, program, lodging, transport), list every difference, and change nothing until the user agrees (#341). Reached from the trip-folder reminder below, from trip work, or by hand. Calendar read tools and two scoped Bash commands (the config lookup and the changed-paths helper) only; a change is routed by whose event it is first (conference or lodging marker → that module, else `update_event`), and the user's yes is the only gate for a write.
- **event-modules** — The door to the event modules (#593). Its description is trigger phrases (a conference program, 會議, 研討會, 學會大會, 議程, プログラム, スケジュール; a booking confirmation for a stay), so the skill list itself leads to `rules/event-modules.md` and the two module contracts, which define what a module builds. The body restates none of them, runs `bin/find-ical-config.sh` before events are built and says, before any event is created, when nothing would be routed or a config was skipped for its ownership or permissions (section 2 of the skill handles each outcome of the finder; never a silent default calendar), and builds nothing itself: `archive-event`, `quick-event` and the create workflow of `calendar-management` apply the modules. Pre-approves the calendar read tools and the scoped finder command only.
- **archive-event** — Archive a meeting or event into Calendar from a narrative source (a meeting notice, an announcement, a message thread): the time is the source's authoritative one, a later correction in the thread included, the source is recorded in the event notes, and any value the source did not state is labelled. The boundary with `/quick-event` is the source, not completeness: a fully specified notice still belongs here whenever its basis should be recorded; `/quick-event` is for times the user states directly with nothing to cite (#180).

### Commands (`commands/`)

- `/today` — Today's events + pending reminders, grouped by time
- `/week` — This week's events overview
- `/quick-event` — Fast event creation flow
- `/remind` — Quick reminder creation
- `/check-tcc` — Print current TCC state and this binary's `--setup` command (v1.9.1+)

### Rules (`rules/`)

- **eventkit-error-debugging.md** — TCC-first rule: when EventKit tools return `accessDenied` / `insufficientAccess` / `unknownAuthState`, always suspect TCC state before code bugs. Routes Claude to `troubleshoot-tcc` skill rather than retry-and-hope or premature code investigation.

- **event-modules.md** and **modules/** — what one input becomes: a conference program (`modules/conference.md`, an all-day umbrella plus one event per scheduled item) or a hotel booking (`modules/lodging.md`, one all-day event keyed by reservation number; a cancellation is deleted only after the user says yes). Switch a module off with `<module>_module: off` in `.claude/.ical/config.yaml`.
- **calendar-routing.md** — which calendar a folder's events land in (`calendar_routing` in the nearest `.claude/.ical/config.yaml`).

### Hooks (`hooks/`)

- `check-mcp.sh` — Validate MCP server availability on session start
- `verify-weekday.sh` — Sanity-check weekday calculations
- `duplicate-registration.sh` — Duplicate registration warning (#717): on a new session (SessionStart `source` `startup`), when `che-ical-mcp` is also in `mcpServers` of `~/.claude.json` (user scope) or of the nearest `.mcp.json` that has it, from the project folder up (project scope), outputs one JSON object: a `systemMessage` warning for the user with `claude mcp remove che-ical-mcp -s user` / `cd '<folder>' && claude mcp remove che-ical-mcp -s project`, and `hookSpecificOutput.additionalContext` for Claude (plain SessionStart stdout would reach only Claude); the folder is one shell word for bash and zsh (single quotes, or `$'...'` for a name with a backslash, which fish would read differently inside single quotes, or with characters not shown as themselves, as octal escapes), declared data; the note for Claude repeats the command, since some sessions (`claude -p` with plain text) do not show the warning. python runs with `-I`, so a `json.py` in the session folder is not imported. Reads files only (never `claude mcp list`, which starts every server; only regular files of at most 64 MiB), python started with `exec`, removes nothing, always exit 0; matches only the name `che-ical-mcp`; known gaps: local scope is not checked, rejected or `/mcp`-disabled entries still warn, `CLAUDE_CONFIG_DIR` is not read; without a working python3 it does nothing. Tested by `scripts/tests/duplicate-registration-test.sh`
- `itinerary-reminder.sh` (+ `itinerary_reminder.py`) — Trip-folder reminder (#341): `start` on SessionStart records the session's start in `${CLAUDE_PLUGIN_DATA}`; `stop` on Stop, when files changed since then in the folder of the nearest **project-level** `.claude/.ical/config.yaml` (the user-level one does not count), adds one `additionalContext` asking to run `itinerary-check`. Once per interactive session (headless runs get none), never a block, always exit 0; file names reach the model as quoted strings, declared data. `itinerary_check: off` turns it off, `itinerary_ignore:` skips globs. Tested by `scripts/tests/itinerary-reminder-test.sh`

### Binary distribution (`bin/`)

`che-ical-mcp-wrapper.sh` auto-downloads the notarized binary from GitHub releases on first install. See `mcpb/README.md` in the source repo for `.mcpb` bundle installation.

## Version history (recent)

- **v1.9.0** (2026-05-11) — TCC access gate refactor (#108 Phase 2): removed `hasCalendarAccess` / `hasReminderAccess` cache anti-pattern; replaced with per-call `EKEventStore.authorizationStatus(for:)` check via new `AuthorizationGate` + `AuthorizationStatusSource` test seam. Bundles `--print-tcc-path` diagnostic flag (#109).
- **v1.8.1** (2026-05-11) — Phase 1: `mcpb/README.md` post-install / upgrade TCC permission setup guide.
- **v1.8.0** (2026-05-11) — Wire-format consistency wave (#101 cluster): `detail_level` / `fields` / `display_timezone` / `limit` response-shape parameters.

See `CHANGELOG.md` in source repo for full history.

## Source

https://github.com/PsychQuant/che-ical-mcp

## Working with this plugin

### When user reports calendar / reminder issues

1. **First**: read the error. If it's TCC-flavored (`accessDenied` / `insufficientAccess` / `unknownAuthState` / "permission denied"), apply `rules/eventkit-error-debugging.md` — invoke `troubleshoot-tcc` skill or suggest `/check-tcc` command.
2. **Second**: if TCC is verified healthy and the tool still fails, then debug the tool itself per normal investigation (re-read the relevant tool's MCP schema, check arguments, look for `calendarNotFound` / `invalidTimeRange` / etc.).
3. **Never**: blindly retry a TCC-flavored error or suggest reinstall as first action.

### When user wants to work with calendar / reminders

Use `calendar-management` skill as the entry point — it covers tool selection, argument shapes, common workflows. Use slash commands for shortcuts (`/today`, `/week`, `/quick-event`, `/remind`).

### When making bulk operations

- Prefer batch tools (`create_events_batch`, `delete_events_batch`, `move_events_batch`) over loops, except where reminders are needed: `create_events_batch` cannot set them, so an event module (`rules/event-modules.md`) creates events one by one with `create_event`
- Always use `--dry-run` first for destructive ops (see `delete_events_batch` schema)
- Before mass-creating, check the target calendar with `list_events` or `search_events`. `find_duplicate_events` only compares events in different calendars and refuses fewer than two, so it does not answer for one calendar

### TCC permission model (mental model)

- TCC binds grants to **binary path + Developer ID + signing requirement**, NOT cdhash
- Same Developer ID + same path = grant survives binary upgrades (verified across v1.7.x → v1.9.0)
- v1.9.0+ checks status per-call so user-driven changes (a System Settings switch / future macOS policy shifts) surface immediately
- `--mcpb` install path: `~/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP`
- Never offer `tccutil reset <service> com.checheng.CheICalMCP`: it fails with `OSStatus error -10814` for this bare binary (no LaunchServices registration; README erratum, #357).
- For a TCC record the binary no longer satisfies (#154): see the reference's section 3 on `[drift] TCC.db …` lines: the line may be about another install's record, so change nothing in System Settings from it; collect and report.
- Which grant macOS checks, and what to click or switch on: [grant-attribution](skills/troubleshoot-tcc/references/grant-attribution.md). That file holds the start-up decision (#343), its trade-off, the tables for the server's stderr and for `--setup`, and what applied before v1.23.0 (#168, #170). Do not restate any of it here or in another document: `GrantGuidanceTripwireTests` fails on a sentence that does (#672).
