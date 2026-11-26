# che-ical-mcp — Plugin Overview

macOS Calendar & Reminders MCP server with native EventKit integration. Binary shipped as `.mcpb` bundle (Claude Desktop) and via wrapper auto-download (Claude Code plugin).

## Components

### Skills (`skills/`)

- **calendar-management** — Primary guide for using the 29 MCP tools (event CRUD, reminder CRUD, batch operations, search, conflict detection, duplicate finding, --cli mode). Reference for what each tool does and when to use it.
- **troubleshoot-tcc** — TCC permission diagnostic walkthrough. Use when user reports calendar tools failing silently / permission denied / missing dialog after upgrade. Wraps the v1.9.0 `--print-tcc-path` diagnostic flag into a 6-step fix flow (covers both the binary layer and the host-app / responsible-process layer, #168; from v1.23.0, the server is its own responsible process whenever the host has no full Calendar and Reminders access of its own, #343).
- **quota** — Use-it-or-lose-it quotas (#327): declarations in `~/.claude/.ical/quotas.yaml` (found by `bin/find-ical-config.sh --quotas`, no walk-up), dates from `bin/quota-dates.sh`, what to write from `bin/quota-plan.sh`. v1 is per-period only: one one-off reminder per period with `Period: <key>`, records written down as `Record: <key>`, notes ending in `quota-module: <id>`. Operations: declare, update (labels in place; a changed schedule replaces the open reminders), retire (asks first), list, sync (creates the next 90 days).

- **itinerary-check** — Compare the calendar with what just changed about a trip (registration, payment, program, lodging, transport), list every difference, and change nothing until the user agrees (#341). Reached from the trip-folder reminder below, from trip work, or by hand. Calendar read tools and two scoped Bash commands (the config lookup and the changed-paths helper) only; a change is routed by whose event it is first (conference or lodging marker → that module, else `update_event`), and the user's yes is the only gate for a write.
- **event-modules** — The door to the event modules (#593). Its description is trigger phrases (a conference program, 議程, プログラム, スケジュール; a booking confirmation for a stay), so the skill list itself leads to `rules/event-modules.md` and the two module contracts. The body restates none of them, runs `bin/find-ical-config.sh` before events are built (exit 1 means no config file applies, and a file found with exit 0 but without a valid `calendar_routing` block routes nothing either: say so and offer one, adding the block to the found file rather than writing another; a nearer config skipped for its permissions is reported and, when a farther one is then accepted, asked about; never fall back to a default calendar silently; any other exit status is reported and asked about), and builds nothing itself: `archive-event`, `quick-event` and the create workflow of `calendar-management` apply the modules. Pre-approves the calendar read tools and the scoped finder command only.

### Commands (`commands/`)

- `/today` — Today's events + pending reminders, grouped by time
- `/week` — This week's events overview
- `/quick-event` — Fast event creation flow
- `/remind` — Quick reminder creation
- `/check-tcc` — Print current TCC state + ready-to-paste re-prompt commands (v1.9.1+)

### Rules (`rules/`)

- **eventkit-error-debugging.md** — TCC-first rule: when EventKit tools return `accessDenied` / `insufficientAccess` / `unknownAuthState`, always suspect TCC state before code bugs. Routes Claude to `troubleshoot-tcc` skill rather than retry-and-hope or premature code investigation.

- **event-modules.md** and **modules/** — what one input becomes: a conference program (`modules/conference.md`, an all-day umbrella plus one event per scheduled item) or a hotel booking (`modules/lodging.md`, one all-day event keyed by reservation number; a cancellation is deleted only after the user says yes). Switch a module off with `<module>_module: off` in `.claude/.ical/config.yaml`.
- **calendar-routing.md** — which calendar a folder's events land in (`calendar_routing` in the nearest `.claude/.ical/config.yaml`).

### Hooks (`hooks/`)

- `check-mcp.sh` — Validate MCP server availability on session start
- `verify-weekday.sh` — Sanity-check weekday calculations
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
- For a stale entry: switch CheICalMCP on, or off and on, in System Settings → Privacy & Security → Calendar / Reminders (#382); `--setup` is the re-prompt path. Do not offer or run a machine-wide reset.
- **Two-layer authorization (#168)**: besides the binary's own grant, macOS TCC may attribute access to the **responsible process** (host app). Claude Desktop spawns `.mcpb` servers via `Helpers/disclaimer` → the `.mcpb` binary is its own TCC client (one layer). Claude Code spawns `~/bin/CheICalMCP` directly; on v1.21.0 and earlier, with `CHE_ICAL_MCP_NO_DISCLAIM=1`, or (v1.23.0+) when the host context already has full access, there is no disclaim → attribution follows the host context, whose System Settings entry shows as a bare version number (e.g. `2.1.202` = `~/.local/share/claude/versions/<version>`). Operative rule: keep BOTH the `CheICalMCP` entry AND the host-layer entry ON for the host you use — both-ON is a **sufficient** condition; whether the binary layer is *also* strictly necessary (AND-gated vs. only the responsible-process layer mattering) is not conclusively established (#168), so this says "keep both ON", not "both are required"
- **Self-disclaim (#343; v1.22.0 under Claude Code by default, v1.23.0+ status-aware)**: From v1.23.0 the rule depends on the grant macOS checks for this binary, that of its responsible process (which is not always the process that starts it), and it is the same for every host: before any dispatch the binary reads that context's authorization status. If it already has full access to both Calendar and Reminders (Terminal, VS Code, a Claude Code version-number entry, any host), that grant is kept and nothing is re-exec'd. A host that a policy (a configuration profile or Screen Time) restricts for either service keeps its attribution too, because CheICalMCP's own grant is not what that policy covers (#367). Otherwise, including a host with only one of the two or one the user denied, the binary re-execs in place as its own responsible process (`posix_spawn` + `POSIX_SPAWN_SETEXEC` + disclaim, the call Claude Desktop's `disclaimer` makes; pid and stdio unchanged), so macOS checks the `CheICalMCP` grant, the one `--setup` creates. This covers the MCP server, `--cli`, `--print-tcc-path` and `--setup`; `--setup` re-execs under any host, because it is the action that creates CheICalMCP's own grant. (v1.22.0 re-exec'd by default only when Claude Code was the responsible process, and under any host when `CHE_ICAL_MCP_FORCE_DISCLAIM` was set.) Trade-off: once CheICalMCP's own grant is allowed, any process that runs this binary from a context without full access of its own (another app, a script, a launchd or cron job, a Claude Code session, `--cli` included, and a host the user denied Calendar or Reminders to; not a host a policy restricts, which keeps its attribution, #367) reads Calendar and Reminders under that grant without a separate consent. v1.22.0 did this by default only under Claude Code, and for any caller that set `CHE_ICAL_MCP_FORCE_DISCLAIM`, without a notice. `CHE_ICAL_MCP_NO_DISCLAIM=1` keeps host attribution for the environment that sets it; it does not stop another process from running the binary without it. `CHE_ICAL_MCP_FORCE_DISCLAIM=1` re-execs even under a host with a grant of its own, but not under a host a policy restricts (the opt-out wins over it; a re-exec prints one stderr line (#361)). Not verified: CI does not cover reading the calendar through the re-exec. On 2026-10-28 v1.22.0 read the calendar through a forced re-exec with `--cli`; a re-exec that a Claude Code worker launched through `ClaudeCode.app` triggers by itself, and server mode after the re-exec, have not been observed yet. `--print-tcc-path` prints the kernel's answer as `TCC attribution`; the parent chain is not what TCC checks
- **Seeing a re-exec (#361)**: the server's record is its stderr, one line per re-exec. `--print-tcc-path` reports only its own start, through `CHE_ICAL_MCP_DISCLAIMED`, which a parent could set, so its line is marked not verified.
- **`EKEventStore.authorizationStatus(for:)` is context-dependent (#168)**: it reports the attribution of the *calling context*, not an absolute property of the binary — two different binaries return identical status from the same Claude Code shell. Diagnose a host's tool calls from that host's own context (Claude Code → its Bash tool; Desktop → the startup-banner lines in its MCP log)
- **Claude Code updates rotate the versioned binary path** → on v1.21.0 and earlier, or with `CHE_ICAL_MCP_NO_DISCLAIM=1`, the host-layer grant can silently go stale after an update (#170); re-check the version-number entry when calendar tools break right after a Claude Code upgrade (from v1.23.0 the rotated path has no grant, so the binary re-execs and uses CheICalMCP's own grant)
