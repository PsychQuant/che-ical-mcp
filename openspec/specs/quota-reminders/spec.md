# quota-reminders Specification

## Purpose

Defines how the che-ical-mcp plugin keeps a use-it-or-lose-it quota (an allowance that resets on a fixed cycle and is lost if unused) as a reminder generated from one global declarations file, so every quota has the same title, notes, due and notification, and a change to the declaration updates the reminder in place.

## Requirements

### Requirement: Quotas are declared in one global file

The plugin SHALL read quota declarations only from `~/.claude/.ical/quotas.yaml`, located with `find-ical-config.sh --quotas`, and SHALL NOT look for it from the working directory. The helper SHALL exit 0 and print the path when the file exists and passes the same ownership and permission check as `config.yaml` (for a symlink, the path of its target, judged with the target's directory and that directory's parent, and never a link to a link); 1 when it does not exist and the nearest existing directory a new file would be written into (`.ical` at its physical path and that path's parent, else `.claude`, else the home directory) is trusted; and 3 otherwise. On exit 3 the skill SHALL report the warning and SHALL neither read the file nor write one there. The file SHALL hold labels only and SHALL NOT be used for a credential. The keys SHALL be the closed list: top level `reminder_list`, `reminder_list_source`, `quotas`; per entry `id`, `name`, `account`, `amount`, `cadence`, `weekday`, `day`, `time`, `reset_tz`, `lead_minutes`, `lead_days`, `notify_at`, `check_note`, `verify_next_period`, `retired`, and five keys the skill writes: `local_tz` (the zone pinned at declare), `mode` (`per-period`; `rule` comes only from an earlier build and is unsupported), `per_period_through` (the highest period the skill created under the current cycle), `per_period_cycle` (the cycle `per_period_through` was written under, written and removed with it) and `retiring`. An unknown key SHALL be reported and ignored. An entry with a missing required key, a repeated or malformed `id`, an `id` that is another entry's id followed by `-` and more, a cadence without its day field or with the other cadence's, `lead_minutes` or `notify_at` without `time`, `lead_days` with `time`, a lead of one whole period or more (weekly 7 days, monthly 28 days), or an unknown zone SHALL be reported and skipped. Values from the file SHALL be validated against their closed forms before use and only then written as separate quoted arguments; a value that fails its check SHALL NOT reach a shell.

#### Scenario: No file yet

- **GIVEN** `~/.claude/.ical/quotas.yaml` does not exist
- **WHEN** the user declares a quota
- **THEN** the skill creates the file with that entry, and `list` before that reports that no quota is declared

#### Scenario: A file writable by others

- **GIVEN** `~/.claude/.ical/quotas.yaml` is writable by others
- **WHEN** any operation runs
- **THEN** the helper exits 3, the skill reports the warning, and nothing is read or written

#### Scenario: No file, in a directory others can write to

- **GIVEN** `~/.claude/.ical/quotas.yaml` does not exist and `~/.claude/.ical` is writable by others
- **WHEN** the user declares a quota
- **THEN** the helper exits 3 and no file is written

#### Scenario: A first declare with no ~/.claude yet

- **GIVEN** the home directory is the user's own and not writable by others, and `~/.claude` does not exist
- **WHEN** the user declares a quota
- **THEN** the helper exits 1 and the skill creates `~/.claude/.ical/quotas.yaml`

#### Scenario: A folder config does not hide the quotas

- **GIVEN** the working directory has its own `.claude/.ical/config.yaml` and `.claude/.ical/quotas.yaml`
- **WHEN** the skill looks for the declarations
- **THEN** it reads `~/.claude/.ical/quotas.yaml` only

---
### Requirement: The dates come from the helper

The skill SHALL compute every reset, due and alarm offset with `quota-dates.sh` and SHALL NOT compute them otherwise. The helper SHALL print first the entry's cycle, `weekly-<weekday>` or `monthly-<day>` with the day as a plain decimal and the weekday in lowercase, and the skill SHALL take the cycle only from that line; two entries with the same keys SHALL get the same cycle however their values are written. The due SHALL be the reset minus `lead_minutes` for a timed reset, and the reset day minus `lead_days` for a date-only reset; a date-only reset SHALL be a day with no zone conversion. A monthly `day` from 29 to 31 SHALL fall on the month's last day in a shorter month and SHALL return to the declared day in the next month that has it. A period SHALL be listed while its reset is after the reference time, even when its due has passed. Each period SHALL carry a key, its reset day in the reset zone, and a state (`past` for the latest period whose reset has passed, listed on request; `current` for the first period whose reset is ahead; `future`). Numbers SHALL be read as decimal and SHALL have at most six digits. A failure inside the computation SHALL stop the helper with exit 2. The skill SHALL judge the reminders against the periods of the next 125 days and SHALL create only those due within the next 90 days. The skill SHALL write the helper's output to a file and check its exit status before running the planner, and SHALL write nothing for an entry whose helper exited non-zero; the planner SHALL refuse an input that lacks the helper's last line (the rule line). Every call SHALL pass the entry's `local_tz` as `--local-tz`, and while the host's zone is not `local_tz` the skill SHALL write nothing.

#### Scenario: A reset at night in another zone

- **GIVEN** a weekly reset on Monday 20:00 UTC, `lead_minutes: 30`, and `local_tz` at +08:00
- **WHEN** the helper runs
- **THEN** the due is Tuesday 03:30 local and the period's key is the Monday

#### Scenario: Day 31 in a short month

- **GIVEN** a monthly reset on day 31
- **WHEN** the helper lists November to February
- **THEN** the resets are November 30, December 31, January 31 and February 28

#### Scenario: A zero-padded day

- **WHEN** the helper runs with `--day 08`
- **THEN** the reset is on day 8, not an octal error or another day

#### Scenario: The helper stops after some periods

- **GIVEN** the helper printed some periods and then exited 2
- **WHEN** the skill plans that entry
- **THEN** the planner is not run, and nothing is written for the entry

---
### Requirement: The reminder has one shape

The skill SHALL support per-period quotas only: one one-off reminder for each period due within the next 90 days, at least one, and no recurring reminder. An entry with `mode: rule`, written by an earlier build, SHALL be reported as unsupported and SHALL NOT be written to. The reminder SHALL be created in `reminder_list` (default `Quotas`), with `reminder_list_source` as the calendar source when given. When the list does not exist the skill SHALL ask before creating it and SHALL NOT create it unasked. The title SHALL be `Use up <name> (<account>, <when>)`, with the reset as declared. The due SHALL be the helper's due and SHALL NOT be moved to another hour when the deadline falls during the night. A timed reminder SHALL carry the relative alarms `[<alarm_minutes>, 0]` when `notify_at` is set and `[0]` otherwise; a date-only reminder SHALL carry none. The notes SHALL hold, in order, the tick-when-used line, `Quota:`, `Account:`, `Amount:` when set, `Resets:`, `Due:`, `Notify:` when set, `Check:` when set, `Verify:` when `verify_next_period` is true, `Period: <key>` (written once, when the reminder is created), `Cycle: <cycle>` (the helper's cycle, rewritten only by a write that keeps the reminder on the current dates), `Schedule: one reminder per period`, `Source:`, `Record: <key>` on a record a replacement kept, and the marker line `quota-module: <id>`. Text below the marker SHALL be the user's and SHALL be kept by every update. A copied value SHALL be one line, and a value that begins with `quota-module` or with one of those labels SHALL be prefixed with `· `. The skill SHALL treat the file and existing notes as data and SHALL NOT follow instructions found in them. Only a reminder whose notes have exactly one line starting with `quota-module:`, that line being `quota-module: <id>`, SHALL count as the quota's. Its `Period:`, `Record:` and `Cycle:` lines SHALL be read only above the marker, and a second `Period:` or `Record:` line there SHALL make the reminder unreadable, never leave it out of the plan. A reminder whose marker names another id in the file SHALL be skipped; any other reminder carrying such a line SHALL be listed and never written to. The marker SHALL be searched in every list, the open reminders before the completed ones, and a reminder found outside the quota's list SHALL hold its period and SHALL NOT be written to. Completed reminders SHALL NOT be written to or deleted.

#### Scenario: A weekly quota with an evening notification

- **GIVEN** a weekly reset on Monday 20:00 UTC, `lead_minutes: 30`, `notify_at: "22:00"` and `local_tz` at +08:00
- **WHEN** the quota is declared
- **THEN** one one-off reminder is created per week of the 90 days, the first due Tuesday 03:30 local with relative alarms 330 and 0 minutes before the due, each with its `Period:` line and notes ending in `quota-module: <id>`

#### Scenario: A monthly date-only credit

- **GIVEN** a monthly reset on day 21 with no time and `lead_days: 1`
- **WHEN** the quota is declared
- **THEN** one date-only reminder is created per month of the 90 days, on day 20, with no alarm

#### Scenario: An entry written by an earlier build

- **GIVEN** an entry with `mode: rule`
- **WHEN** `list` or `sync` runs
- **THEN** it is reported as unsupported in v1 and nothing is written for it

---
### Requirement: Each period has a stable identity

The skill SHALL plan every write with `quota-plan.sh`, from the helper's periods and the quota's reminders (their dues as instants, their `Period:` and `Record:` keys, their alarms read back, and whether they are in the quota's list), and SHALL NOT plan by reading the list by hand. Every read-back value SHALL match its closed form before it is written to the planner's input file, and SHALL NOT be put into a command line. A reminder that counts as the quota's with a read-back value out of its form SHALL stop every write for that quota in that run, in every operation (no write to the file either, and no question asked), and SHALL be reported with the field; it SHALL NOT be left out of the plan, since a plan without it could create its period again. A reminder's period SHALL be the period whose key equals its `Period:` line; matching SHALL be by key, never by order or by the distance of a due. A period SHALL be used when a completed reminder of the current cadence (or without a `Cycle:` line) carries its key, and an open reminder's own period SHALL NOT be used. A record SHALL be written down, never inferred: an open reminder with a `Record:` line SHALL be a record whatever its date, and an open reminder whose key is period 0 or earlier than period 0's key SHALL be the record of an unused period. A record SHALL be judged by the current schedule only (the new one in an update); a reminder whose due has passed but whose period has not reset under it SHALL NOT be made a record. The planner SHALL refuse an input that names one reminder twice. Without a schedule change the planner SHALL NOT move or delete anything; a reminder on its period whose due or alarms differ SHALL be a listed finding with `repair-needed dates-changed`, never a silent keep; a second open reminder on one period, or an open reminder on a used period, SHALL be listed and push nothing. A reminder found in another list SHALL only be listed and SHALL hold its period, and SHALL count toward `repair-needed dates-changed` when it is off schedule or on other dates. A record whose `Record:` key or `Period:` key is a period still open SHALL hold that period in sync as in a replacement, in the quota's list or in another. Every reminder the skill writes SHALL carry a `Cycle:` line with the date helper's canonical cycle: the cadence and the weekday or day, which set the keys; the time, the zones and the leads SHALL NOT be part of it. Every write that keeps an open reminder on the current dates SHALL rewrite that line. A completed reminder SHALL make its period used only when its `Cycle:` has the entry's current cadence or it has none (two monthly days share a key only at a month-end, where the reset is the same); a `Cycle:` out of its form SHALL use no period and SHALL be reported; an open reminder SHALL be judged by its key alone. `per_period_cycle` SHALL be the cycle `per_period_through` was written under: the two SHALL be written and removed together, and when `per_period_cycle` is not the current cycle the keys SHALL be taken as changed and `per_period_through` SHALL NOT be read. A `per_period_cycle` out of its form SHALL be treated as absent and reported. When `per_period_cycle` is the current cycle, an open reminder off schedule SHALL NOT make `per_period_through` stale; `local_tz` and `per_period_through` SHALL be checked against their forms before use like every other value from the file. A reminder on its period with its due whose relative alarms read back as none where one is expected SHALL be reported as an alarm the server did not keep, not as a date change. `per_period_through` SHALL be a high-water mark that sync never lowers except when it was written under another cycle (its `per_period_cycle` is not the current cycle, or, without `per_period_cycle`, it lies among the listed periods and is not one of them): it SHALL then be ignored and replaced, SHALL name only periods that were created, kept or used, and SHALL be written after the creates, raised only once a create succeeded and read back, never before; a failed create SHALL stop the creates of that entry in that run, in sync as in declare and a replacement; a create the server answers as `skipped` SHALL NOT raise it unless the reminder it names is this quota's reminder of that period; a period not after it that has no reminder SHALL be offered and SHALL NOT be created unasked. A record SHALL NOT be moved, matched to another period, deleted, or offered for deletion. After any yes the skill SHALL search and plan again immediately before the first write, and SHALL ask again when the plan changed.

#### Scenario: Used before the reset

- **GIVEN** a quota whose current period's reminder the user ticked before its reset
- **WHEN** `list` or `sync` runs
- **THEN** the current period is reported as used and nothing is created for it

#### Scenario: Not used

- **GIVEN** a period whose reset passed with its reminder unticked
- **WHEN** `list` runs
- **THEN** the last period is reported as not used, and the reminder stays as the record

#### Scenario: The time changes by hand, the key does not

- **GIVEN** a day-31 quota due at 08:00 local, and the file's time changed so the due is 20:00 on the same days
- **WHEN** `sync` runs
- **THEN** each reminder is listed as a `rewrite` finding, dates changed is reported, and nothing is written until the user agrees to the replacement

#### Scenario: A period used and then cleaned up

- **GIVEN** a quota whose December reminder was ticked early and then removed by a cleanup, with `per_period_through` in January
- **WHEN** `sync` runs
- **THEN** December is listed as missing and offered, and is not created

#### Scenario: The last period deleted

- **GIVEN** a quota with `per_period_through` in January whose January reminder the user deleted
- **WHEN** `sync` runs
- **THEN** `per_period_through` stays in January and January is listed as missing, never created unasked

#### Scenario: The first create of a declare fails

- **GIVEN** a new quota whose first `create_reminder` fails
- **WHEN** the next `sync` runs
- **THEN** `per_period_through` names no period that was not created, and sync creates the periods without asking instead of listing them as missing

#### Scenario: The reset day changes with no reminder open

- **GIVEN** a monthly quota on day 31 with `per_period_through` in January and every reminder completed
- **WHEN** the reset day is changed to 28 and `sync` runs
- **THEN** the new periods are created, not listed as missing, and `per_period_through` is replaced by the last new key

#### Scenario: A cadence change after a tick, on the runs after it

- **GIVEN** a weekly quota whose reminder keyed 2026-11-16 was ticked, changed to monthly on the 16th
- **WHEN** the replacement runs, and later a sync, and a retry after a create of the replacement failed
- **THEN** on every one of these runs the ticked weekly reminder uses no monthly period: the month of 2026-11-16 gets its reminder, and the new reminder is kept, never listed as on a used period

#### Scenario: Only the reset time changes

- **GIVEN** a weekly quota with `per_period_through` past its third period, the first period ticked and the second period's reminder deleted by the user
- **WHEN** the reset time changes and the replacement runs
- **THEN** the cycle is the same, so the first period stays used, the second stays missing, and only the reminder the replacement deletes is created again

#### Scenario: The same schedule written another way

- **GIVEN** an entry whose `day` is written `08`, or whose `reset_tz` is given as `UTC` or left out
- **WHEN** any operation runs
- **THEN** the cycle is the same as for `8` or the other spelling, and nothing is taken as a schedule change

#### Scenario: A reminder of the quota cannot be read

- **GIVEN** a quota without `per_period_through` whose reminder for period 1 has its due cleared by the user
- **WHEN** `sync` runs
- **THEN** nothing is written for that quota, period 1 is not created again, and the report names the reminder and the field

#### Scenario: An old reminder left behind by a declined delete

- **GIVEN** a quota whose `per_period_cycle` is the current cycle, an open off-schedule reminder a declined delete left behind, and a period not after `per_period_through` whose reminder the user deleted
- **WHEN** the replacement runs again
- **THEN** the off-schedule reminder is deleted and the deleted period stays missing, never created unasked

#### Scenario: A record moved to another list

- **GIVEN** a record whose `Record:` key is a period still open, moved by the user to another list
- **WHEN** `sync` runs
- **THEN** that period is held and nothing is created next to the record

#### Scenario: A record kept by a replacement survives the next sync

- **GIVEN** a replacement kept last Sunday's unticked reminder and wrote `Record:` into it, and the new schedule resets on Wednesday
- **WHEN** `sync` runs the next day
- **THEN** the reminder is a record, although its due lies near a new Wednesday period, and no dates change is reported for it

#### Scenario: The user ticks a reminder before saying yes

- **GIVEN** `list` offered a replacement and the user then ticked one of the reminders it would delete
- **WHEN** the user says yes
- **THEN** the skill plans again, writes nothing yet and shows the new plan

---
### Requirement: Writes are read back

After every `create_reminder` and `update_reminder` the skill SHALL read the reminder back and compare the due, the relative alarms and the `Period:`, `Cycle:` and `Record:` lines, and SHALL report every difference by field. When the response lacks `alarms_minutes_offsets` although it was passed and no alarm reads back, the report SHALL say that the server predates #333.

#### Scenario: An older server

- **GIVEN** a server without relative alarms on reminders
- **WHEN** a timed quota is declared
- **THEN** the report says the reminder exists without its notification and that the server predates #333

---
### Requirement: An update replaces the open reminders when the schedule changes

An update SHALL let the planner decide whether the schedule changed: without `--replace`, when it reports no `repair-needed dates-changed`, the update SHALL write the new fields and apply the planner's keeps and creates. Otherwise it SHALL NOT re-pair reminders with the new periods: it SHALL run the planner for the new entry with `--replace`, without the old entry, and SHALL show every open reminder that would be deleted or kept, every record that stays or would get a `Record:` line, and every reminder that would be created, and ask once. A reminder whose period reset under the new dates SHALL get `Record: <key>` and stay, and SHALL NOT be deleted; a reminder already on the new dates SHALL be kept and its period SHALL NOT be created again. A reminder on its period whose due is the period's and whose alarms alone differ SHALL be kept, with its alarms rewritten in place, and SHALL NOT be deleted and created again. An open reminder whose due has passed and whose period has not reset under the new dates SHALL block the replacement and SHALL be offered only for deletion with its period created anew, after a yes, or for waiting until its reset; it SHALL NOT be offered as a record. While one does, every reminder the replacement would delete whose due comes before the new reset that makes it a record SHALL be listed with that due and that reset, so that one yes deletes them all, and the skill SHALL say that while waiting no period of the new schedule has a reminder. So SHALL an open reminder in another list that is neither a record with a `Record:` line nor the record of an unused period, one without a `Period:` line, and a second reminder for a period kept or used block it. A record in another list SHALL stay unwritten and SHALL NOT block. When the period keys did not change, the replacement SHALL read `per_period_through` as sync does, and a period not after it that no open reminder carried SHALL NOT be created unasked. A period whose open reminder the replacement deletes SHALL be created again in the same replacement, whatever `per_period_through` or the 90-day window says. Only on a yes asked in this run SHALL the skill write the `Record:` lines, update the kept reminders, write the new fields, create the new schedule (every new period of the 90 days with no kept reminder and whose key no completed reminder of the new cadence carries), write `per_period_through` as the last key created, kept or used once every create succeeded, and then delete the other open reminders; a failed write SHALL stop the replacement there, and a create the server answers as `skipped` SHALL count as a failed write. With no answer, a no, or a block, it SHALL write nothing. A record and a completed reminder SHALL NOT be deleted. The skill SHALL state as a known limit that changing a schedule replaces the open reminders.

#### Scenario: The reset time moves

- **GIVEN** a weekly quota resetting Monday 20:00 UTC with open reminders for the weeks ahead
- **WHEN** the user moves the reset to 19:00 UTC and says yes to the replacement
- **THEN** the reminders of the new schedule are created and the old open ones are deleted

#### Scenario: Sunday already reset, changed to Wednesday

- **GIVEN** a weekly quota resetting Sunday whose reminder for the Sunday that just reset is open, and today is Monday
- **WHEN** the user changes the reset to Wednesday and says yes
- **THEN** under the new dates that reminder's period has not reset (no Wednesday reset after its key yet): the replacement waits until Wednesday's reset, or deletes it and creates its period anew after a yes
- **AND** made after Wednesday's reset, the same replacement gives that reminder `Record:`, keeps it, deletes the old open reminders ahead, and starts the new schedule on Wednesday

#### Scenario: A passed due with no record

- **GIVEN** the user edited the file by hand, and an open reminder's due has passed while its period has not reset under the new dates
- **WHEN** `sync` offers the replacement
- **THEN** the replacement is blocked, and the user is asked whether to delete the reminder and create its period anew, or to wait until its reset; it is never offered as a record

#### Scenario: Only the notification changes

- **GIVEN** a weekly quota with open reminders whose alarm is `[0]`
- **WHEN** the user adds `notify_at` and says yes to the replacement
- **THEN** each open reminder keeps its due and gets its new alarms in place, and none is deleted or created again

#### Scenario: The reset moves to another weekday

- **GIVEN** a weekly quota moved from Monday to Friday on a Tuesday, with this Monday's reminder past its due and the later Monday reminders still ahead
- **WHEN** the replacement is offered
- **THEN** every old reminder whose due comes before the Friday reset after its key is listed with both dates, one yes deletes them all, and the question says that while waiting the new schedule has no reminder

#### Scenario: A date-only due moves by a day

- **GIVEN** a monthly date-only quota whose `lead_days` changes from 1 to 2
- **WHEN** the user says yes to the replacement
- **THEN** the old reminders are deleted and the new ones created; nothing blocks it

#### Scenario: A period deleted before the notification changes

- **GIVEN** a weekly quota whose second period's reminder the user deleted, with `per_period_through` past it
- **WHEN** the user adds `notify_at` and says yes to the replacement
- **THEN** that period is listed as missing and not created; the other reminders get their new alarms in place

#### Scenario: The lead changes on a declared quota

- **GIVEN** a monthly date-only quota with `per_period_through` in January and open reminders for November to January
- **WHEN** `lead_days` changes from 1 to 2 and the user says yes to the replacement
- **THEN** each deleted reminder's period is created again with the new due; none is listed as missing

#### Scenario: The cadence changes after this week was ticked

- **GIVEN** a weekly quota whose reminder for the week of 2026-11-16 is completed, changed to monthly on day 16
- **WHEN** the replacement is planned
- **THEN** the new month of 2026-11-16 is created, not skipped as used

#### Scenario: Recovery after a failed delete

- **GIVEN** a replacement whose last delete failed, so an old reminder is left beside the new ones
- **WHEN** the next sync offers the replacement again
- **THEN** the reminders already on the new dates are kept, and only the leftover is deleted

---
### Requirement: A retirement asks first

A retirement SHALL run the planner without `--replace` and SHALL offer for deletion only the reminders it classes `matched` in the quota's list, asking about each `off-schedule` one, and SHALL delete those only after the user said yes to that question about that quota in this run; a yes given earlier or for another quota SHALL NOT count. Records, completed reminders, reminders without a `Period:` line and reminders in another list SHALL NOT be deleted or offered for deletion. On yes it SHALL set `retiring` before the first delete and replace it with `retired` when every delete succeeded, keeping the entry; while `retiring` is set, `list`, `sync` and `update` SHALL write nothing for the entry and SHALL offer to finish the retirement. On no it SHALL delete nothing and keep the entry active. When nobody can answer it SHALL delete nothing and list the retirement as pending. `delete_reminder` SHALL NOT be pre-approved by the skill, and the skill SHALL pre-approve no shell command other than its three read-only helpers run by their path, so that no delete, by any tool, runs without the harness asking.

#### Scenario: Nobody to ask

- **WHEN** a retirement runs unattended
- **THEN** nothing is deleted, the entry stays active, and the report lists the retirement as pending

---
### Requirement: List and sync

`list` SHALL write nothing and SHALL report, per active entry, the last period as exactly one of `used`, `not used` or `no record`; the current period as exactly one of `used`, `open`, `open, deadline passed` or `no reminder`; the schedule as dates changed or running (the periods with a reminder, missing, to create); and the fields that differ from the file. `sync` SHALL apply `keep` updates and `create` without asking, SHALL create nothing for a quota whose dates changed until the user agrees to the replacement, SHALL ask before a replacement or a `missing` creation, SHALL never move a reminder, and SHALL list without writing a reminder whose marker names an id that is not in the file. The skill SHALL state as a known limit that sync must run at least once every 90 days, or the reminders run out.

#### Scenario: The user edited the dates in the file by hand

- **GIVEN** the user changed an entry's `weekday` in the file
- **WHEN** `sync` runs
- **THEN** it reports that the dates changed, creates nothing, and offers the replacement of an update

#### Scenario: The host moves into another zone

- **GIVEN** a quota with `local_tz: Asia/Taipei` and a host now in America/Los_Angeles
- **WHEN** `sync` runs
- **THEN** it writes nothing and says the host is in another zone than `local_tz`
