# che-ical-mcp Plugin

Claude Code plugin for macOS Calendar & Reminders management using native EventKit.

> ## ℹ️ Claude Code plugin vs `.mcpb` Claude Desktop install
>
> **Both paths work as of v1.14.0.** Two earlier Desktop regressions that broke the `.mcpb` install are now resolved: write-denial on Desktop 1.6608.2+ (missing personal-information entitlements — fixed v1.11.0, [`#154`](https://github.com/PsychQuant/che-ical-mcp/issues/154)) and a whole-server tool-injection drop on Desktop 1.18286.0 (a literal `&` in the manifest `display_name` — fixed v1.14.0, [`#166`](https://github.com/PsychQuant/che-ical-mcp/issues/166)). Use this **Claude Code plugin** for `~/bin` auto-download + wrapper-managed upgrades; use the [`.mcpb` bundle](https://github.com/PsychQuant/che-ical-mcp/releases/latest) for Claude Desktop one-click install.

## Features

- **29 MCP Tools**: Complete calendar and reminder management with attendees / organizer support, batch operations, undo/redo, and one-call cleanup
- **Skills**: Guided calendar management workflow
- **Commands**: Quick shortcuts for common operations
- **Auto-detection**: Automatically finds installed MCP binary
- **Setup check**: Warns if MCP is not installed on session start (version-aware auto-download since v1.7.2)
- **i18n Week Support**: Configurable week start day (Monday/Sunday/Saturday/System)
- **Per-event timezone**: Each event can carry its own timezone instead of relying on the system default
- **Day-of-week verification hook** (PreToolUse): catches "Friday 2026-04-26" mismatches before they reach Calendar.app
- **Multi-day hook** (PreToolUse): a period of days about to be written as a timed event, which would cover the week view, is refused, and the reason tells Claude how to send it as an all-day event. A period is refused every time; any other event of 24 hours or longer is refused once, and when that refusal offers it, the same call passes if it is sent again in that session within a day (when the refusal cannot be recorded, the first call passes). It needs a `~/bin/CheICalMCP` that knows `--check-event-input`; with an older one nothing is refused (#743)
- **Flexible date parsing + fuzzy matching**: natural-language date strings + close-match suggestions when calendar / event names don't exactly match

## Installation

### Step 1: Install MCP Server (if not already installed)

On macOS 14, replace `latest/download` with `download/v1.25.0`: later versions need macOS 15.

```bash
# Download the binary
mkdir -p ~/bin
curl -L https://github.com/PsychQuant/che-ical-mcp/releases/latest/download/CheICalMCP -o ~/bin/CheICalMCP
chmod +x ~/bin/CheICalMCP
```

Or download `.mcpb` from [Releases](https://github.com/PsychQuant/che-ical-mcp/releases) for one-click install.

On first use, macOS will prompt for **Calendar** and **Reminders** access - click "Allow".

### Step 2: Install Plugin

#### Method A: Plugin Directory (Development)

```bash
claude --plugin-dir /path/to/che-ical-mcp/plugin
```

#### Method B: Add to Settings

Add to `~/.claude/settings.json`:

```json
{
  "plugins": [
    "/path/to/che-ical-mcp/plugin"
  ]
}
```

## How It Works

The plugin automatically detects your MCP installation from these locations:
- `~/bin/CheICalMCP`
- `/usr/local/bin/che-ical-mcp`
- `~/Library/Application Support/Claude/mcp-servers/che-ical-mcp/` (MCPB)

A **SessionStart hook** checks if the MCP is properly installed and shows setup instructions if needed.

A **trip-folder reminder** (#341): in a folder with a project-level `.claude/.ical/config.yaml`, when files change during a session (a receipt archived, a program revised, a booking saved), a Stop hook asks Claude once per interactive session (never in `claude -p`, Agent SDK or scheduled runs) to run `itinerary-check`, which compares the calendar with what changed and changes nothing until you agree. A calendar module it hands a change to writes nothing before that yes either. Your yes to its table is the only gate for a write: if your settings already allow calendar writes, nothing else stops one. It is on by default: existing project-level configs start getting the reminder after upgrading. Put `itinerary_check: off` in that config to turn it off, or `itinerary_ignore: [drafts/]` to skip files (`/drafts/` skips only the one at the top of the folder; sync clients such as Dropbox, and another session in the same folder, also change files; `.DS_Store` is always skipped). It compares modification times, so a file copied with its old time kept (`unzip`, `cp -p`, some sync clients) is not seen, and neither is a fact that exists only outside the folder. The user-level `~/.claude/.ical/config.yaml` does not turn it on. **Known limit:** a session run as a Claude Code background job may get no reminder: such a session's processes have been seen with `CLAUDE_CODE_SESSION_ATTENDED=0` while a person was answering in it, and whether the main agent's Stop hook sees that value is not known yet.

## Included Components

### MCP Server

| Server | Description |
|--------|-------------|
| `che-ical-mcp` | macOS Calendar & Reminders via EventKit |

### Skills

| Skill | Description |
|-------|-------------|
| `calendar-management` | Comprehensive guide for calendar operations |
| `troubleshoot-tcc` | 5-step EventKit / TCC permission diagnostic; whose access macOS looks at and what to do are in its `references/grant-attribution.md` |
| `archive-event` | Archive an event from a narrative source (meeting notice, announcement, mail thread) with correction tracking and source citation |
| `quota` | Declare a use-it-or-lose-it quota (weekly limit, monthly credit) in `~/.claude/.ical/quotas.yaml` and keep one reminder per period in sync, matched by the period's reset day: declare, update (a changed schedule replaces the open reminders, after one yes), retire, list (last period used or not, current period open or used), sync (creates the next 90 days; run it at least once per 90 days) (`/che-ical-mcp:quota`; needs v1.23.0 or later for the notification) |
| `itinerary-check` | Compare the calendar with what changed about a trip (registration, payment, program, lodging, transport), list the differences, change nothing until you agree (#341) |
| `event-modules` | The door to the event modules: a conference program (會議, 議程, プログラム, スケジュール) or a stay booking confirmation reaches `rules/event-modules.md` and the module contracts; checks for a `calendar_routing` config first and says so when nothing would be routed or a config was skipped (section 2 of the skill handles each outcome of the finder); builds nothing itself, the entry points (`archive-event`, `quick-event`, `calendar-management`) do (#593) |

### Commands

| Command | Description |
|---------|-------------|
| `/today` | Show today's events and pending tasks |
| `/week` | Show this week's calendar overview |
| `/quick-event` | Create event from natural language |
| `/remind` | Create reminder from natural language |
| `/check-tcc` | Run the TCC permission diagnostic checklist |

## Usage Examples

```
/today                           → See today's schedule
/week                            → Weekly overview
/quick-event Meeting at 2pm      → Create event quickly
/remind Buy groceries tomorrow   → Create reminder
```

Or just ask naturally:
- "What's on my calendar next week?"
- "Create a meeting with John tomorrow at 3pm"
- "Show my pending reminders"
- "Add a reminder to call mom"

## Available Tools (29)

### Calendars (4)
- `list_calendars` - List all calendars
- `create_calendar` - Create new calendar (not undoable: its `undo` is refused and the entry discarded, #273)
- `update_calendar` - Update calendar metadata (not undoable: its `undo` is refused and the entry discarded, #273)
- `delete_calendar` - Delete calendar or reminder list (cannot be undone, with everything in it: its `undo` is refused and the entry discarded, so the next `undo` reverts the operation recorded before it, #273); `require_empty: true` refuses a non-empty one (#328)

### Events (12)
- `list_events` / `list_events_quick` — list by range or shortcut
- `search_events` — keyword search
- `create_event` / `update_event` / `delete_event` — single ops
- `copy_event` — copy an event across calendars; `delete_original` moves it like `move_events_batch` and refuses recurring events (#226); `undo` of a plain copy deletes the copy (#273)
- `check_conflicts` — time-overlap detection
- `create_events_batch` / `move_events_batch` / `delete_events_batch` — batch ops; `move_events_batch` moves in place (keeps recurrence and attendees), takes `span` / `occurrence_dates`, and reports `method` / `id_changed` per event (#226)
- `find_duplicate_events` — surface duplicates for cleanup

### Reminders (10)
- `list_reminders` / `search_reminders` / `list_reminder_tags` — list/search items carry `has_recurrence`, `recurrence_rules` and a `due` object (#194); a date-only due is overdue only once its day has ended in the host time zone, and its `due_date` strings read as 00:00 of that day (#297, behavior change)
- `create_reminder` / `update_reminder` / `complete_reminder` / `delete_reminder` — `complete_reminder` returns `operation` (write outcome), `observed` and `next_occurrence`; read `operation.status`, not legacy `is_completed` (#194); `update_reminder` moves the start date and absolute-date alarms with `due_date` and reports them in `date_sync` (#227); `realign_to_due` puts them onto the due date instead and `date_sync.aligned` says whether they agree with it (#235); a bare `YYYY-MM-DD` `due_date` makes the reminder date-only instead: no time on the due or the start, and absolute-date alarms removed (#267); a bare-date `create_reminder` / `create_reminders_batch` row returns `date_sync` with `aligned` judged on the saved reminder, and a written due that reads back missing gives `aligned: false` (#301)
- `create_reminders_batch` / `delete_reminders_batch` — batch ops; one `undo` recreates the reminders a `delete_reminders_batch` call deleted (#243)
- `cleanup_completed_reminders` — single-call cleanup of all completed reminders (`dry_run=true` default; new in v1.7.2); one `undo` recreates what it deleted (#243)

### Undo / Redo (3, process-local)
- `undo` / `redo` / `undo_history` — redo writes only completions again; for any other entry it writes nothing, answers `success: false` and drops that entry from the redo history (#247). A batch undo restores every item, or after a failure keeps only the items not yet restored (#248). It is refused before any write, with the entry kept, when the calendar or list an item goes back into is missing or read-only; giving up with `discard_id` drops every item of the entry (#248, #287)

## Permissions

This plugin requires macOS permissions:
- **Calendar**: Read/write access to Calendar.app events
- **Reminders**: Read/write access to Reminders.app tasks

## Version

Plugin version: 2.1.0 (matches MCP server version)

### Changelog

**Unreleased**
- **`archive-event`: source snapshots can be turned off, and a file the manifest lists keeps its name** (#675) — *plugin shell only*: `source_snapshots: false` keeps no snapshot, and `source_snapshots_raw: false` keeps the structured files without the raw source, for a project folder that is synchronised to other places. A later reading's structured files get names of their own (`program-2.json`) instead of the earlier ones being renamed, so a refused manifest write leaves nothing listed under a wrong name. A set's folder is found again when its umbrella was made again; a screenshot is recorded as an image; the source URL is kept without a user name and password; a partial correction stays marked until a reading holds the whole source. `itinerary-check` does not read a snapshot's raw source, and takes the `.json` file of the latest reading that lists one.

**2.1.0** (2026-12-27)
- A period of days is no longer written as a timed event (#743): a new hook refuses the call before the write and gives Claude the all-day form. A long event with clock times is refused once and passes when Claude sends the same call again.

**2.0.0** (2026-12-26)
- **BREAKING — macOS 15 is required** (#727). On macOS 14 the wrapper installs v1.25.0, the last version that runs there.
- An idle server no longer wakes up, and MCP 2026-07-28 is served (#727).
- `archive-event` finds a mapped single event again (#715), and reports a refused state write (#640).

**1.25.0** (2026-12-12)
- **`archive-event` keeps a snapshot of every archived source in the project folder** (#674) — *plugin shell only*: a source line could name a mail, but not a web page whose program lived in a script, a PDF, or a page revised later, and nothing kept the structured program the events were built from. Every archive (a single event, a conference program, a stay) now writes `<source_snapshots>/YYYY-MM-DD_<short name>/` with `_manifest.json`, the source under `raw/` (kept out of git by the folder's own `.gitignore`) and the structured file; `state/archives.json` points to it; the event's source line keeps its Message-ID or URL, which the folder's manifest records for each reading. `source_snapshots` is a new config key, relative to the working directory, default `sources`. Reading a source again adds a reading to the same folder, also when every change is kept or declined, and reports what changed, without changing any module's dedup. The snapshot is written after the calendar writes.

**1.24.0** (2026-12-11)
- **Grant-attribution guidance moved to one reference file** (#672) — *documentation only*: the `troubleshoot-tcc` skill, `/check-tcc`, `plugin/CLAUDE.md` and the `eventkit-error-debugging` rule no longer say whose grant macOS checks or what to click; they point to `skills/troubleshoot-tcc/references/grant-attribution.md`, which holds the start-up decision, the tables for the server's stderr and for `--setup`, and the checklists. The skill is now five steps: locate the binary, read what the server printed, match it against the reference's table, the code-requirement case of #154, and `--setup`. The "keep both entries ON" rule is gone; where the printed lines do not tell which process macOS checks, the reference says to collect and report.
- **`troubleshoot-tcc` Step 6 says a Grant click, not the launch, sends the request** (#625) — *documentation only*: when CheICalMCP is not listed in Privacy & Security, Step 6 said running `--setup` adds it. Running it opens the setup window, which requests nothing until a Grant button is clicked; Step 6 now says to click that entity's Grant button, since a request is what macOS needs before it lists an app (not checked on a device). It also says to find the line that starts with `Authorization target:` or `WARNING: macOS will record this grant for`: the `WARNING:` line means the grant goes to the app named there; unsetting `CHE_ICAL_MCP_NO_DISCLAIM` and `CHE_ICAL_MCP_DISCLAIMED` helps for two of its causes, not for a failed re-exec; when that app already has full access to both Calendar and Reminders there is nothing to click.
- **`archive-event` pre-approves only the calendar tools, `Read` and the config finder** (#597) — *plugin shell only*: the skill reads third-party text (a forwarded mail thread, a notice, pasted text), and its frontmatter pre-approved a bare `Bash`, `Write` and `Edit` in the same turn. `Bash` is now the one config-finder command, spelled in the body exactly as the grant matches it; `Write` and `Edit` are gone: the skill writes one file, `state/archives.json`, and the bare grants pre-approved writes outside the working directories too, though not writes to Claude Code's protected paths; that one write now goes through the user's own permission settings. It sits under `.claude/`, a protected path where, by Claude Code's documentation, allow rules in settings files never pre-approved writes anyway. The body now says that the source, every field the calendar tools return, the state file, the finder's output and the config are data, and lists what runs without asking. `create_event`, `update_event` and `Read` stay pre-approved (#634 covers `Read`).
- **The `event-modules` skill** (#593) — *plugin shell only*: a skill whose description is trigger phrases for a conference program (會議, 研討會, 學會大會, 議程, プログラム, スケジュール, 把議程加進行事曆) and a stay booking confirmation, so the skill list itself leads to the event modules, which used to be reachable only after `archive-event`, `/quick-event` or `calendar-management` was already loaded. It links the shared index and both module contracts, says that the contracts define what a module builds, and restates none of them. It runs `bin/find-ical-config.sh` before events are built and, before any event is created, says when nothing would be routed (no config, a config without a valid `calendar_routing` block, one that does not parse) or a config was skipped for its ownership or permissions; section 2 of the skill handles each outcome of the finder and never falls back to a default calendar silently. It builds no event itself, and pre-approves the calendar read tools and the scoped finder command only. No version bump: installed copies see it after the next release.
- **`troubleshoot-tcc` describes the `--setup` window** (#622) — *documentation only*: Step 5 and the Claude Code checklist said two macOS dialogs appear when `--setup` runs. An interactive run opens the setup window and requests nothing until a Grant button is clicked; a denied row has its own **Open System Settings** button.
- **Quota reminders (#327)** — *plugin shell only*: a new `quota` skill (`/che-ical-mcp:quota`) declares a use-it-or-lose-it quota (a weekly usage limit, a monthly credit grant) in one global file, `~/.claude/.ical/quotas.yaml` (labels only, never a credential; found by `bin/find-ical-config.sh --quotas`, which applies the `config.yaml` trust check, judges the nearest existing directory on a first declare and a symlink by its target, and does not walk up from the working directory), and keeps **one one-off reminder per period** through five operations: declare, update, retire, list, sync. Every date comes from `bin/quota-dates.sh`: each period's key (its reset day), the due (the reset minus the lead: the real deadline, also at night), and the alarm (`[<n>, 0]` with `notify_at`, `[0]` without, none for a date-only reset); day 29–31 fall on the month's last day in a shorter month (the clamp rule Stripe documents). Every write is planned by `bin/quota-plan.sh` from the periods and the reminders' keys: each reminder carries `Period: <key>`, matching is by key, and a period ticked before its reset is used. **Records are written down**: when a schedule change keeps the reminder of a period that already reset under the new dates, it gets `Record: <key>` and stays a record whatever its date; an open reminder whose due passed while its period has not reset under the new dates is never made a record: the replacement waits, and the user chooses to delete it and create its period anew, or to wait until its reset; every old reminder that would block a later run in turn is listed at once with its due and reset, so one yes covers them all. A replacement keeps the reminders already on the new dates, so after a failed delete the next one removes only the leftover; a failed write stops it there. A reminder whose alarms alone changed (`notify_at` added, changed or removed) is rewritten in place, never deleted and created again: the server's duplicate check (title and due) would skip the new one and the delete would then leave the period with nothing, so a skipped create also stops a replacement before any delete. `per_period_through` is written only after the creates read back; one the current schedule does not produce shows a schedule change even when no reminder is left open, and a replacement that keeps every key still leaves a period the user deleted uncreated, while every period whose reminder it deletes is created again. Each reminder carries its cycle (`Cycle:`, the cadence and weekday or day that set the keys, printed by the date helper in one canonical form) and the entry stores the cycle of its high-water mark as `per_period_cycle`, written and removed with `per_period_through`: a completed reminder of another cadence uses no period on any later run (two monthly days share a key only at a month-end, the same reset), and a change of time or zone alone is not a schedule change. A reminder of the quota with a read-back field out of form stops every write for the quota in that run instead of being left out of the plan. The skill pre-approves only its three read-only helpers, run as one pipe, so every other shell command, the binary's `--cli` included, asks first. Retire deletes only the reminders the planner classes as on their period in the quota's list. A hand-built reminder that repeats is never adopted. A reminder ticked between the two searches (one id twice) stops the plan until the reminders are searched again. An update that only changes labels edits the reminders in place; **an update that changes the dates replaces the open reminders** after one yes (records first, then the new schedule, then the deletes). `sync` creates the reminders of the next 90 days, never lowers `per_period_through` (a period created and then deleted is offered, not recreated), lists a reminder in another list without writing it, and reports a hand edit of the dates instead of creating beside it. The local zone is pinned as `local_tz`; while the host is in another zone nothing is written. Read-back values are checked against closed forms and handed to the planner through a file. **v1 is per-period only** (verify round 5): an entry with `mode: rule` from an earlier build is reported as unsupported and left alone. **Known limits:** sync must run at least once every 90 days or the reminders run out; changing a schedule replaces the open reminders (text below their marker goes with them). Shell tests for the three helpers run in CI. **Needs the binary that ships #333** (relative alarms on reminders, v1.23.0 and later). Device checks (2026-11-09, iCloud, repo-built binary through `--cli`, disposable lists, every read scoped to them): per-period reminders read back with their `Period:` lines, dues and alarms; ticking a period leaves it used; deleting an open reminder leaves completed reminders and records unchanged; a `Record:` line written into a kept reminder reads back, and a replacement created the new schedule and deleted the old open reminders while the record stayed. Not checked on a device: the skill end to end through a session MCP.
- **Conference module: recommendation layer** (#346) — *plugin shell only*: give picks together with a pasted program and each named slot event gets a recommendation in its title, notes and location (`rules/modules/conference-recommend.md`). The mode comes from your message, then `conference_mode` (`standard` or `recommend`) in the same `.claude/.ical/config.yaml` as `conference_module`, then `standard`; a recommendation is removed only when your message asks, or you answer remove or yes to a row that says so. No binary change.
- **Trip-folder reminder and the `itinerary-check` skill** (#341) — *plugin shell only*: in a folder with a project-level `.claude/.ical/config.yaml`, a Stop hook reminds once per session, when files changed there, to run `itinerary-check`, which lists differences between the calendar and the trip and changes nothing until you agree. **On by default: existing project-level configs start getting the reminder after this upgrade.** `itinerary_check: off` turns it off; `itinerary_ignore:` skips globs.

**1.23.0** (2026-11-08)
- **The lodging and conference contracts pass the check-out day (the day after the last day) on create and on update** (#364): the server reads a date-only all-day end the same way on `create_event` and `update_event`. `create_event` `skipped` now means a same-titled event of the same kind (timed, or all-day starting on the same day). Needs the binary that ships #364.

- **The skill, `/check-tcc` and the plugin docs describe the status-aware self-disclaim rule (#343)**: the server keeps the host's grant only when it has full access to both Calendar and Reminders, or when a policy restricts the host (#367); any other host, Claude Code included, re-execs onto CheICalMCP's own grant, which `--setup` creates. After upgrading, run `~/bin/CheICalMCP --setup` once in the foreground if CheICalMCP is not granted yet, then restart the client.

- **Lodging module (#342)** — *plugin shell only*: a hotel booking confirmation, change notice or cancellation notice (or a stay the user states with check-in and check-out dates and a place) becomes **one** all-day event over the nights stayed, with the street address in `location`, the property name, nights and check-out day in the title, and the check-in requirement, reservation number, plan, amount, cancellation terms and source in the notes (never a card number). The event is keyed by the **reservation number** in a `lodging-module: <number>` marker line, so a change of dates updates it. A stay with no confirmation is created only from stated dates and a place, titled `（未確認）`. A cancellation shows the event and **asks before deleting it**. Nights without a booking are reported, never created. `lodging_module: off` in `.claude/.ical/config.yaml` turns it off. Shared rules for every module gain four lines: a module deletes only an event it created or adopted and only after the user's yes to that question in that run (the conference module still deletes nothing), several matching modules each build their own events and resolve their own calendar (the conference contract now leaves a stay to the lodging module), a module does nothing on a point where nobody can answer and lists it as pending, and for a source keyed by an identifier the latest message carrying it is authoritative. Measured on one device (iCloud, host +09:00; Google and Exchange not measured): a date-only `end_time` is the exclusive check-out day on `create_event` and when an update turns a timed event into an all-day one, but includes that day on `update_event` of an event that is already all-day, so the contract passes the last night then and always reads the event back and corrects it with one more update when it differs; the conference umbrella is exposed to the same difference on its updates (#364). Secrets (card numbers, PINs, door or login codes) are never copied into the notes, a cancellation is deleted only after a yes given to that question in that run (an unattended run lists it as pending), and a change or cancellation notice that finds no event asks instead of creating. A change notice is applied field by field (a notice that only moves the dates keeps the address and the check-in requirement); only a message from the booking party that states the change counts as a notice, and a different sender domain asks first; every message with a reservation number, and any message in a thread that already produced a stay, goes to the module; every message with a reservation number is searched in the routed calendar and then in all calendars, and a hit in another calendar asks before it is updated; a cancellation leaves a record so an old confirmation does not bring the stay back (the latest record wins); a `create_event` that the server answers with `skipped` is never reported as created: the module compares the markers and, for another reservation with the same title and dates, creates again with the reservation number added to the title; `archive-event` §2 reads the mapped event's notes (all calendars, a range covering the event; not found counts as unknown) before updating it and never updates a stay as a single event, with the lodging module off too, while a flight or meeting in the same thread is still archived; a hotel message that does not repeat the number is matched through the thread's state entry; copied text cannot become a labelled line (a `conference-module` marker keeps the conference module's own rule). A stay's dates are always read without `display_timezone` (measured: a zone west of the host reads the start a day early, one east reads the end a day late); the thread's first Message-ID is not used for a stay, and any message carrying a known reservation number goes to the module, so a traveler's reply cannot be written into the stay by the single-event steps. `archive-event` has its own stay paragraph: the latest booking-party message carrying the reservation number is authoritative (the sender-and-time rule is replaced), and the stay is stored in `state/archives.json` under `<message-id>#lodging:<reservation>` with its reservation number and, after a cancellation, `cancelled_at`, so it does not overwrite a conference umbrella from the same message; a booking archived before the module (bare key) is offered for adoption. Not verified: the full device flow of create, change notice, cancellation and the unconfirmed-stay upgrade through the entry points; only the date behavior was measured.

**1.22.0** (2026-10-27)
- **Under Claude Code, the `troubleshoot-tcc` skill, `/check-tcc` and the plugin docs describe the new attribution (#343)**: when Claude Code is the responsible process the server re-execs as its own responsible process, so only the `CheICalMCP` entry is checked; other hosts keep host attribution. After upgrading, allow the macOS prompt for CheICalMCP once, or run `~/bin/CheICalMCP --setup` in the foreground. `CHE_ICAL_MCP_NO_DISCLAIM=1` restores host attribution; `CHE_ICAL_MCP_FORCE_DISCLAIM=1` re-execs under any host. Not verified: reading the calendar through the re-exec under a Claude Code host.

**1.21.0** (2026-10-27)
- **Conference module (#338)** — *plugin shell only*: a conference program (one named occasion on consecutive days with at least two separately scheduled timed items; not a single meeting's agenda) becomes one multi-day all-day umbrella event (official name, venue, day-by-day overview in notes; start and end given as dates, because an all-day event is read in the host's zone) plus one timed event per item in the conference's time zone, each created with `create_event` (`create_events_batch` cannot set reminders); sessions in the same slot in different rooms become one event with the rooms in notes, and your own talk is its own event; sessions you did not register for are created with the title prefixed `（未報名）`. Every event's notes carry two marker lines (`conference-module: <name> | <first day>`, `conference-module-item: …`); text you write below them is kept on every update. Re-pasting or correcting a program finds the set by those lines and updates it; sessions match by title and start time, so a changed title or start time, and any hand-built event without the marker, is shown in a mapping table for one confirmation; nothing the module did not create is written to without that confirmation, and nothing is deleted. Attended sessions get a reminder 15 minutes before and your own talk 60 and 15 minutes before (none on unregistered sessions; the module adds none to the umbrella, though your calendar's own all-day alert may apply); reminders are set on creation and when registration changes, so ones you edit survive a re-paste. The calendar is resolved once through routing (#337) for the whole program. `conference_module: off` in `.claude/.ical/config.yaml` turns it off. Contract: `rules/event-modules.md`, `rules/modules/conference.md`; `archive-event`, `/quick-event` and `calendar-management` point to it (a program archived from a thread maps its Message-ID to the umbrella in `state/archives.json`). Session times are local times plus `timezone`; a single-day input that would trigger asks once whether you want a program or one event (unless you called it a conference); updates carry the conference's zone too; a message that corrects only some items is applied to the existing set. `/quick-event` now pre-approves the read-only `search_events` and `list_events` for the module's dedup; its updates still ask. No binary change.

- **Per-folder calendar routing (#337)** — *plugin shell only*: a folder's `.claude/.ical/config.yaml` can route events to calendars by kind with a `calendar_routing` block (`kind`, `calendar`, non-empty `includes`, optional `source`). The config is the nearest one walking up from the working directory (closest wins, never merged; the walk stops at a git repository boundary or `$HOME`), then `~/.claude/.ical/config.yaml`. `archive-event`, `/quick-event` and `calendar-management` resolve the calendar through one shared rule, `rules/calendar-routing.md`, and every creation reports `Routed to <calendar> by rule '<kind>' from <config path>` or why it was not routed. An event that matches no rule keeps today's calendar choice; one that matches two rules asks you. `default_calendar` keeps its meaning (`archive-event` only, not a routing fallback), and a config with only `default_calendar` behaves as before. New helper `bin/find-ical-config.sh` with shell tests in `bin/tests/`. No binary change.

- **Undo of a whole-series delete restores the series' exceptions inside the scan window (#285)**: an occurrence deleted on its own earlier stays deleted, one edited on its own comes back as a separate one-off event; the series' first occurrence is always kept from the rule, and exceptions outside the window still come back from the rules; the undo text says which. Binary change; the plugin shell is unchanged.

**1.20.0** (2026-10-10)
- **BREAKING (behavior) — a date-only reminder is overdue only once its day has ended (#297)**: `is_overdue` and `filter: "overdue"` in `list_reminders` read a date-only due as a day in the host time zone, not as 00:00, so a reminder due today is not overdue at any time today; `sort: "due_date"` puts it before the timed dues of its day; its `due_date` / `due_date_local` (also in `search_reminders`) print 00:00 of that day in the host time zone, and a start stored as 00:00 without a zone reads as a day in `start` (`time: null`).
- **A date-only create reports `date_sync`; a vanished due reads `aligned: false` (#301)**: a bare-date `create_reminder`, and each date-only row of `create_reminders_batch`, re-reads the saved reminder and returns `date_sync` like `update_reminder` (a timed create is not re-read, #308); `update_reminder` now returns `aligned: false`, where it used to leave `aligned` out, when a written due reads back missing. A skipped duplicate reports a match of the request's own kind, so a bare date with an exact date-only duplicate carries no "has a time" note.
- **Reminder and event dates are read and written in the Gregorian calendar (#299)**, not the host's region calendar (Buddhist, ROC, Japanese, Islamic), so such a host no longer writes or reads the wrong year; the bare-date duplicate check compares days, not instants.
- **BREAKING (behavior) — a bare `YYYY-MM-DD` `due_date` makes a date-only reminder (#267)** on `create_reminder`, `create_reminders_batch` and `update_reminder`, instead of 00:00 with a time; on update the start date becomes that day and absolute-date alarms are removed (Reminders.app would keep showing an alarm's time), relative and location alarms stay, and `date_sync` counts what was removed. A date-only create writes the start as the same day too. The create duplicate check keeps its rule (a bare date compares as 00:00 of that day); it now reads dates in the Gregorian calendar, with a date-only value at 00:00 in the host zone, so on a non-Gregorian host calendar, or for a stored date-only due that carries a time zone, its result can differ from before.
- **`update_reminder` `realign_to_due` (#235)**: puts the start date and absolute-date alarms onto the due date (new or current) whatever it moved by, anchored on the earliest absolute-date alarm, the date Reminders.app displays; refused with `clear_due_date` or when there is no due date at all. `date_sync.aligned` reports whether the start date and that alarm agree with the due date, and a start date EventKit creates during the write reads `set` instead of `absent`.
- **A timed due date written to a floating reminder keeps its explicit time zone (#237)**, so iCloud Web no longer shows it shifted by the UTC offset.
- **BREAKING (behavior) — `undo` / `redo` refuse to overwrite a change a person made after the operation (#236)**: undo re-reads the item and refuses, writing nothing and keeping the entry, when a field it would overwrite or delete was changed since (fields already changed back do not count; a create-undo compares everything the item holds, and for a recurring event created here also occurrences edited on its own, within four years). An alarm sound and coordinates added to a place are not treated as edits and are overwritten. The error names the fields; whoever made the change decides whether to change it back and retry, or to drop the entry with `undo` + `discard_id` (the only choice for occurrences edited on their own, a series whose occurrences could not be checked, and a series whose rule was shortened by an update or delete of an occurrence and the following ones). An occurrence counts as edited when it differs from the series in any compared field (alarms, time zone and place included); one back at the series' values does not. A missing item's error now names it and `discard_id`.
- **BREAKING (behavior) — undo of an `update_event` that touched a recurring event is refused (#236)**: one occurrence (also a detached occurrence by its own id), span "future", span "all", or rules added or removed. Nothing is written, the message says to revert the change in Calendar if wanted, and the entry is discarded so earlier entries stay undoable. An update or move recorded on a one-off event is refused the same way if the event repeats by the time of the undo. Undo of a one-off event's update is otherwise unchanged; a safe recurring restore is #263.
- **Undo of a `span: "all"` `update_event` no longer deletes the series (#262)**: it removed every occurrence but a detached copy of the first (data loss, in v1.19.0 and earlier); it is now refused.
- **`list_reminders` and `search_reminders` report the start date and time-based alarms (#231)**: new `start` field (in the `due` shape) and `alarms` (relative `minutes_before`, or absolute `absolute_date`); location alarms stay in `location_trigger`.
- **Undo keeps what it used to flatten (#228, #230, #242, #244, #245)**: reminder undo keeps location alarms, recurrence and URL and restores into the list the reminder was in; event undo keeps absolute-date, location and email alarms and availability; undo of a one-occurrence delete no longer recreates the whole series beside the surviving one; `copy_event` keeps those alarm kinds too.
- **`delete_reminders_batch` and `cleanup_completed_reminders` record undo (#243)**, and a batch undo that cannot finish no longer restores the same items twice (#248).
- **BREAKING (behavior) — `redo` of anything but a completion writes nothing and answers `success: false` (#247)**, instead of moving the record back onto the undo stack.
- **Event tools given a reminder's identifier answer not found instead of ending the server (#260)**, which also lost its undo history.
- **Undo of a created series refuses when one occurrence was moved in time (#311)**: it used to delete the whole series, the moved occurrence included.

**1.19.0** (2026-10-04)
- **BREAKING (behavior) — `move_events_batch` moves events in place (#226)**: the calendar is reassigned, so recurrence, attendees and every other field are kept; the identifier stays the same within an account and changes across accounts (`id_changed` / `new_event_id`). `span` (`this` default / `all`) and `occurrence_dates` handle recurring events; a recurring event without a date is refused. Each result reports `method` and `not_carried_over`; an event already in the target calendar is `unchanged`.
- **BREAKING (behavior) — `copy_event` with `delete_original`** moves the same way and refuses recurring events (#226).
- **`update_reminder` moves the start date and absolute-date alarms with `due_date` (#227)**, so Reminders.app shows the new date; `clear_due_date` also clears them; the response reports `date_sync`. Undo restores start dates and absolute-date alarms.
- **`--self-update` installs only a Developer ID signed, notarized binary** and the shared server skeleton now comes from `che-mcp-kit-swift` 0.2.x (#223/#225).

**1.18.0** (2026-09-09)
- **`undo(discard_id)` clears a jammed history head (#206/#214)**: a blocked top record can be removed explicitly by the stable ID shown in `undo_history`; a missing target is no longer kept as a permanently transient entry. Stale IDs and active history execution are rejected.
- **Completion dates survive undo/redo (#196/#211/#212)**: undo writes back the recorded `completion_date`; repeated completion keeps the original instant; redo restores the saved one.
- **Entity-specific recurrence read fields (#198)**: `event_recurrence_rules` / `reminder_recurrence_rules`, with legacy `recurrence_rules` aliases retained.
- **Moves restore to the original calendar (#208)** and every write tool carries an explicit, tested `destructiveHint` (#202/#209).
- **BREAKING — every boolean tool argument is a strict JSON boolean (#207)**: strings/numbers are rejected before any write; omitted or `null` keeps the default.
- Reminder reads filter/sort/limit inside the actor before snapshotting (#197); `list_reminder_tags` uses the snapshot seam (#203); linear tag parsing (#216); Sendable reminder write results (#215).

**1.17.0** (2026-09-07)
- **Recurring reminders (#194)**: `list_reminders` / `search_reminders` expose `has_recurrence`, structured `recurrence_rules` (incl. `frequency_raw_value`) and a `due` object (`date` / `time` / `timezone` / `date_time`). `complete_reminder` separates the write outcome (`operation`) from the saved object (`observed`) and reports the successor as `next_occurrence` (`confirmed` / `unknown` / `not_applicable`), its status decided once synchronously after save; the message carries the next due in the reminder's own wall clock. Contract: `docs/REMINDER_RECURRENCE.md`.
- **Identity-guarded undo for recurring completions (#204)**: undo/redo act only while the identifier still resolves to the recorded occurrence; otherwise they refuse explicitly and drop the entry so older operations stay undoable. 
- **BREAKING — strict boolean `completed` (#205)**: `complete_reminder`, `list_reminders` and `search_reminders` reject a string or number `completed` before any read or write; omitted or JSON `null` keeps the old meaning (complete / no filter).

**1.16.1** (2026-08-31)
- **Series-deletion undo no longer fails with EKCADErrorDomain 1010** (#191): recurrence rules are captured as value snapshots and rebuilt on restore; a failed `undo` / `redo` now puts its record back on the stack instead of silently consuming it.
- **`all_day` + `timezone` is rejected explicitly** (#190) instead of silently degrading the event to a timed one; a non-object `recurrence` value is rejected instead of silently dropped (#184).

**1.16.0** (2026-08-31)
- **New `archive-event` skill** (#180): archive an event from a narrative source (meeting notice, announcement, mail thread) with update-vs-create keyed on the original notice's Message-ID, mandatory estimate labelling + source citation, and three-tier calendar choice. `quick-event` description sharpened to mark the boundary.
- **`excluded_occurrence_dates`** (#182): skip specific dates in a recurring series at creation time via `create_event` / `create_events_batch`; responses echo the normalized dates + `exclusion_count`; one `undo` removes the whole series including exclusions.
- **Batch and series deletions now record undo entries** (#185): `delete_events_batch` and series deletion are each a single undo unit, consistent with `delete_event`.

**1.15.0** (2026-07-10)
- **Versioned-host drift signal** (#175): the startup banner detects a Claude Code versioned host binary (`~/.local/share/claude/versions/<v>`) with EventKit not fully granted and points at the host-side System Settings toggle instead of `--setup`.
- **`--print-tcc-path` prints its execution context** (#169, #173): the parent process chain up to launchd plus a context-dependence warning; truncation, cycles and `ps` failures are surfaced instead of ending silently.

**1.14.2** (2026-07-07, docs / skill layer only)
- **`troubleshoot-tcc` covers the host-app (responsible-process) TCC layer** (#168): the skill, `/check-tcc`, `mcpb/README.md` and `plugin/CLAUDE.md` document the two-layer authorization model and which System Settings toggles to flip for Claude Code vs Claude Desktop. Binary byte-identical to 1.14.1.

**1.14.1** (2026-07-05, metadata only)
- Tool-count consistency across published surfaces (`server.json`, `PROMOTION.md`, `docs/COMPETITIVE_ANALYSIS.md` corrected to 29 tools). Binary functionally identical to 1.14.0.

**1.14.0** (2026-07-03)
- **Claude Desktop tool-injection drop fixed** (#166): a literal `&` in `mcpb/manifest.json` `display_name` made Desktop 1.18286.0 silently drop the whole 29-tool server from every conversation (Claude Code was unaffected). Changed `&` → `and`; confirmed by single-variable intervention on the failing install + a `ManifestParityTests` regression guard. Also aligned `serverInfo.name` to the kebab manifest id (hygiene; empirically refuted as the cause).
- **#154 sister batch**: csreq-mismatch TCC drift signal (#155, `SecCodeCheckValidity` self-check for the silent-denial class), `.mcpb` denial message no longer dead-ends on `--setup` for the already-`.denied` signature (#158), macOS badge 13.0 → 14.0 (#157), swift-nio 2.96 → 2.101 (#159). 454 tests.

**1.13.0** (2026-06-23)
- **SwiftUI SetupWindow** (#164): interactive `--setup` presents a live-status window (per-entity Grant buttons + resolved binary path) inside the #163 foreground `NSApplication`.
- **Desktop Calendar-denied fix** (#165): `isNonInteractive` misfired on `TERM == nil` for GUI-app-spawned servers → fast-failed before `requestFullAccess`, so the first-grant dialog never appeared through Claude Desktop; now uses a `CGSession` GUI-session signal. 429 tests.

**1.12.0** (2026-06-23)
- **Foreground `--setup`** (#163): interactive `--setup` now runs inside a foreground `NSApplication` so EventKit's Calendar TCC modal actually presents (previously silently denied from a bare CLI async context). Denial messages + startup banner surface the resolved binary path + a copy-pasteable `"<path>" --setup` command for the buried `.mcpb` binary.

**1.11.1** (2026-06-18)
- **`create_event` time-range validation** (#160): symmetric with `update_event` — rejects inverted / zero-duration timed events via a shared `validateTimeRange` guard. 405 tests.

**1.11.0** (2026-06-10)
- **TCC healing re-prompt unblocked** (#154): `Entitlements.plist` now ships `com.apple.security.personal-information.calendars` + `.reminders`. Long-lived installs upgraded from the pre-v1.7.1 ad-hoc era could hit silent permanent Calendar denial on macOS 26.5 — the TCC row stays pinned to the old build's cdhashes while the healing re-prompt was policy-blocked (binary had no entitlements), with every diagnostic reporting green. First launch of this build is finally allowed to re-prompt; approving rewrites the row keyed to the Developer ID requirement. New `EntitlementsPlistTests` + value-aware signed-binary release gate.
- **BREAKING**: deploy floor raised to macOS 14.0 (Sonoma) (#119)
- Non-interactive EventKit access hardening (#131/#143/#144) + verify follow-ups (#146–#150); 401 tests

**1.10.0** (2026-05-12)
- **TCC drift detector + startup banner** (#122): single-shot `[banner]` line on MCP-server-mode startup with version/path/PID + drift signals (TCC.db path mismatch per-service, stale running processes). Banner is advisory, stderr-only, opt-out via `CHE_ICAL_MCP_NO_BANNER=1`. Hardened against CWE-117 stderr-injection on every interpolated value (R1 sanitization).
- **R3.3 production POSIX hygiene fix**: parent pipe write-end fd close in `LiveTCCDatabaseSource` + `LiveProcessInventorySource`. R1's read-before-wait order fix was complementary; R3.3 completes the POSIX EOF contract that local macOS 26 masked via aggressive fd scheduling but GHA macos-15-arm64 reliably deadlocked on.
- **#131 CI hardening**: 8 tests (5 binary-spawn banner + 3 real-server dispatch) compile-time excluded on CI via `#if !CI_BUILD` + `-Xswiftc -DCI_BUILD` workflow flag. Root cause: EventKit framework blocks on TCC prompt in macOS 15 (Sequoia) headless CI sandbox, where macOS 26 (Tahoe) returns `.denied` synchronously. CI runs 330/330; local runs 338/338. Tracked in #131.

**1.9.1** (2026-05-11, plugin shell only)
- 4 plugin-shell additions exposing v1.9.0 TCC features: `troubleshoot-tcc` skill (5-step diagnostic), `/check-tcc` slash command, `eventkit-error-debugging` rule (routes accessDenied/insufficientAccess/unknownAuthState investigations to TCC-first), CLAUDE.md plugin overview.

**1.9.0** (2026-05-11)
- **TCC access gate refactor** (#108 Phase 2, closes #109): removes process-lifetime `hasCalendarAccess`/`hasReminderAccess` cache anti-pattern; replaces with per-call `EKEventStore.authorizationStatus(for:)` cheap check via new `AuthorizationGate` + `AuthorizationStatusSource` test seam. Aligns with Apple TN3153 documented per-call pattern — TCC state changes surface immediately as actionable `accessDenied`/`insufficientAccess`/`unknownAuthState` errors instead of silent fail.
- **`--print-tcc-path` diagnostic flag** (#109): prints binary path, bundle identifier, EventKit authorization status, `tccutil reset` snippet (with bundle ID interpolated), `sqlite3` TCC.db query snippet, and System Settings paths. Designed for `.mcpb` installed users who need to locate the extracted binary path before running `--setup` from Terminal.

**1.8.1** (2026-05-11, documentation only)
- `mcpb/README.md` post-install / upgrade TCC permission setup guide (#108 Phase 1). Diagnoses the silent-failure mode where reinstalling `.mcpb` invalidates the existing TCC grant.

**1.8.0** (2026-05-11)
- **Wire-format consistency wave** — closes #101 cluster (5 issues: #102 #103 #104 #106 #107) in 3 days, full IDD lifecycle + 6-AI ensemble verify per issue
- **Event listing response-shape parameters** (#47/#101): `detail_level` (`summary`/`standard`), `fields` allow-list, `display_timezone` (strict IANA), `limit` (cap 10000) — LLM token-usage tuning
- **Envelope unification — BREAKING wire-format** (#102/#107): `list_events`/`list_reminders` `metadata.returned` removed; all 5 list/search envelopes use top-level `<entity>_count` with pre-limit semantic; `search_reminders.result_count` → `reminder_count`; `search_reminders` gains `limit` parameter
- **Validator hardening** (#101 F1–F3): `Int.max` DoS trap closed, `detail_level`/`display_timezone` validators no longer silent-coerce non-string inputs, `UTC` echo round-trips verbatim
- **Runtime-anchored drift detection** (#103, strengthening #101 M3): `formatEventDict` ↔ `validEventFields` divergence test now via `EventFormattingSource` test seam + `FakeFormattableEvent`
- **CHANGELOG reclass** (#106): wire-format renames moved from `Fixed` → `Changed` (Keep a Changelog 1.1.0)
- **Release pipeline fix**: `build-mcpb.sh` pre-pack defense now derives Team ID from `DEVELOPER_ID` cert via `security find-identity` (was incorrectly comparing SHA hash against `Authority=` human-readable string)

**1.7.2** (2026-05-07)
- **Tool count 28 → 29**: `cleanup_completed_reminders` (#21) — single-call cleanup of all completed reminders, `dry_run=true` default
- **`--self-update` flag** (#49): existing-install upgrade path with SHA-256 verification (#98). Wrapper auto-download covers fresh-install only; this fills the gap
- **Sanitizer hardening cluster** (#73 #74 #80 #85 #86 #94): full C0+DEL escape coverage, executeUndo/executeRedo title interpolation guard, CLIRunner stderr trusted-branch carve-out, DoS amplification cap, thread-safety doc with macOS PIPE_BUF=512
- **CI test workflow** (#51): PR-time `swift build` + `swift test` on macos-latest
- **`make install-signed`** (#50): maintainer dev TCC flow on macOS 26
- **Distribution polish**: README install snippets `rm -f` preamble (#90), zh-TW v1.7.1 sync (#75)
- All 30+ commits with `Refs #N` IDD discipline + 6-AI parallel verify before merge

**1.7.2-pre** (2026-04-22, pre-release plugin shell bump only)
- Plugin wrapper now version-aware: re-downloads `~/bin/CheICalMCP` when binary lags upstream Release

**1.7.1** (2026-04-20)
- Repo URL migration: kiki830621 → PsychQuant org (no behavior change)

**1.7.0** (2026-04-01)
- Attendee + organizer info exposed on read paths
- Tool count reaches 28 (added `find_duplicate_events`, batch operations, etc.)

**1.6.0** (2026-03-30)
- Tool surface broadened to cover full reminders CRUD + tag listing

**1.5.0** (2026-03-29)
- Per-event timezone support (no longer pinned to system locale)
- Undo / redo on calendar mutations
- 28 tools total

**1.3.x – 1.4.x** (2026-02-22 – 2026-03-23)
- Day-of-week verification PreToolUse hook (catches "Friday 2026-04-26" mismatches)
- i18n SessionStart / current-time helper
- Alarms support on `update_event`

**1.0.0 – 1.2.x** (2026-02-06 – 2026-02-23)
- Initial stable release; iCal binary auto-install + update check

**0.8.x – 0.9.x** (2026-01-30)
- Week boundary calculation fix; `week_starts_on` parameter (`system` / `monday` / `sunday` / `saturday`)
- `update_event` time validation fix; `all_day` parameter

## Author

Created by **Che Cheng** ([@kiki830621](https://github.com/kiki830621))
