## MODIFIED Requirements

### Requirement: The archived source is kept as a snapshot in the project folder

For every archive it runs (a single event, a conference program through the conference module, a stay through the lodging module) the skill SHALL keep a snapshot of the source in the user's project folder. A module run from another entry point (`/quick-event`, `calendar-management`) SHALL write no snapshot.

`<base>` is the config's `source_snapshots` value, a path relative to the working directory also when the config was found in a parent directory, or `sources` when no config sets it. A value that is absolute, contains a `..` segment, or resolves (symbolic links followed) outside the working directory SHALL be reported, and no snapshot SHALL be written. Every path the skill writes under the base, and every `snapshot` pointer it reads from `state/archives.json`, SHALL resolve inside the base the same way (symbolic links followed, the working directory resolved too); one that does not SHALL be reported and not used.

A folder SHALL belong to what the run archived: the single event, the conference set (its umbrella) or the stay, as §2 or the module resolved it, recorded as `event_id` in its `_manifest.json`; a folder SHALL be matched only by that field, never by its name. The folder SHALL be found in this order: the state entry's `snapshot` when that folder is inside the base and its manifest's `event_id` is the event the run resolved; otherwise a folder under the base whose manifest has that `event_id`, the entry's `snapshot` then corrected; otherwise a new folder `<base>/YYYY-MM-DD_<short name>/`. The date is the conference's first day, the stay's check-in day or the single event's start day. The short name is the conference's short name, the property name or the event's title, with every character other than a Unicode letter or digit, a space, `-`, `_` and `.` replaced by `-`, leading dots and spaces removed, cut to 40 characters, and `source` when nothing is left. A name already taken by any file or folder SHALL get `-2`, then `-3`, and so on.

The folder SHALL hold `_manifest.json` (`event_id`, and `readings`: one entry per read with `read_at` carrying an offset, `source` being the Message-ID of the thread's original notice, the page's URL without its query and fragment, or `none`, `via` one of `mail`, `web page`, `pdf` and `pasted text`, `assembled`, `raw`, `structured` and `partial`), `raw/` with the source as read in one subfolder per reading, numbered by its position in `readings` (`raw/1/`, `raw/2/`, …), under names the skill chooses (`mail.md`, `page.html`, `script.js`, `document.pdf`, `pasted.txt`, a second file of one kind getting `-2`) and never takes from the source, so a later reading never overwrites an earlier one's source, a `.gitignore` that lists `raw/` (an existing one is never overwritten; `raw/` is added when missing), and the structured file holding the program, stay or event as read and assembled from the reading's source, the values the events were built from: `program.json` and `program.md` for a conference, `stay.json` for a stay, `event.json` for a single event. The structured files and the manifest SHALL hold no value the conference module masks and none of the kinds the lodging module's secrets rule lists.

A run SHALL have three parts. First the resolution: §1, §2 and every question of the module are settled, which fixes the event, set or stay the run writes to, or that it makes a new one, and the snapshot's path is worked out without writing anything. Then the calendar writes (`create_event`, `update_event`, `delete_event`), whose source lines name that path. Then the snapshot, only when at least one calendar write took effect: the folder is made or found for the events the run actually wrote, its `.gitignore` written and read back, then the earlier structured files kept, the new structured file and `raw/` written, and the manifest last, listing what was written. When the `.gitignore` cannot be written or read back, nothing else of the snapshot SHALL be written. A run in which no calendar write took effect SHALL keep no snapshot, make no folder and say so in the report. A create that answers `skipped` with an existing event writes nothing; when the run then writes to that event, the snapshot SHALL follow that event. A cancellation SHALL add a reading to the stay's folder only when the delete took effect. When a write of the snapshot is refused, the files already written SHALL stay and the manifest SHALL list only those; when the folder or its manifest is not made, the report SHALL name the events whose source line names the path.

Reading the same source again SHALL use the folder found as above: a reading is appended, the previous structured files are kept under names carrying their reading's time in full with its offset (`-2` when such a name is taken), and the report lists what differs between the two. For a partial correction the structured file SHALL be the previous one with the named items replaced, so the comparison lists only the named items that changed; without an earlier reading it SHALL hold only the named items, with its reading marked `partial`. A first reading, and a reading compared with a `partial` one, SHALL report no differences. The comparison SHALL NOT change any decision of the conference module's section 6 or of the lodging module's section 4.

The `state/archives.json` entry SHALL gain `snapshot`, the folder's path relative to the working directory. An entry without it SHALL work as before and SHALL NOT be back-filled for readings that happened before; the next archive of that source SHALL write a snapshot and set `snapshot`. The source line of a single event, and of each event of a conference that the run creates, SHALL end with ` · 快照：` and the snapshot's relative path; the skill SHALL NOT rewrite an existing event's notes to add or change the path, and a stay's notes SHALL stay as the lodging module writes them. When the snapshot cannot be written (the user's permission settings refuse it, nobody can approve it, or the path was refused), the calendar work SHALL go on, the report SHALL list the snapshot as pending, the entry SHALL get no `snapshot`, and the report SHALL name the events whose source line names a path that was not made.

The report SHALL name the folder and whether it is new, which reading this is and what differs from the previous one, the events whose source line does not name the snapshot, and any part that is pending and why; when a folder is first made it SHALL say that `raw/` holds the source verbatim.

#### Scenario: A conference program read from a web page

- **GIVEN** a config with `source_snapshots: program` and a conference whose program exists only in a page's script
- **WHEN** the program is archived through the conference module for the first time
- **THEN** `program/<first day>_<short name>/` holds `_manifest.json` with the umbrella's id as `event_id` and the page URL as the reading's `source`, `raw/1/page.html` or `raw/1/script.js`, `.gitignore` with `raw/`, `program.json` and `program.md`; the `state/archives.json` entry carries `snapshot`; each event the run created has a source line ending with the snapshot's path

#### Scenario: The revised program arrives in a new mail

- **GIVEN** a snapshot folder whose manifest's `event_id` is a conference set's umbrella
- **WHEN** a revised program from a new thread is archived and the conference module finds that set
- **THEN** the same folder gets a second reading whose `source` is the new thread's Message-ID and whose raw source is under `raw/2/`, the earlier `program.json` is kept under a name with its reading's time, the report lists what changed, and the module's section 6 decides as it would without the snapshot

#### Scenario: A partial correction

- **GIVEN** a snapshot of a full program
- **WHEN** a message that moves one session is archived as a partial correction
- **THEN** the new `program.json` is the previous program with that session replaced, and the report lists only that session as changed

#### Scenario: A source archived before snapshots existed

- **GIVEN** a `state/archives.json` entry without `snapshot` for a conference set
- **WHEN** a correction of that conference is archived
- **THEN** a snapshot folder is made, its `program.json` holds only the corrected items and its reading is marked `partial`, the report lists no differences, and the entry gets `snapshot`; the events that already exist keep their notes, and the report lists them as events whose source line does not name the snapshot

#### Scenario: Two different events share a name

- **GIVEN** a folder `sources/2026-12-09_ARS/` that already exists, whatever it holds
- **WHEN** a source with the same first day and short name is archived for a new event
- **THEN** its snapshot is `sources/2026-12-09_ARS-2/`

#### Scenario: The write is refused

- **GIVEN** the user's permission settings refuse the write of the snapshot's `.gitignore`
- **WHEN** a notice is archived
- **THEN** the event is created as before, nothing else of the snapshot is written, the report lists the snapshot as pending and names the event whose source line names the path, and the state entry has no `snapshot`

#### Scenario: A stay

- **GIVEN** a booking confirmation with reservation number 123456
- **WHEN** it is archived through the lodging module
- **THEN** the snapshot's manifest has the stay's event as `event_id`, `stay.json` holds no card number, PIN or access code, and the stay's notes are those the lodging module writes

##### Example: the body names the snapshot base and its default

- **GIVEN** the file `plugin/skills/archive-event/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that `source_snapshots` is a path relative to the working directory, also when the config came from a parent directory, and that it is `sources` when no config sets it, and the sentence that a refused base is reported and nothing written

##### Example: the body names the folder and its files

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains `<source_snapshots>/YYYY-MM-DD_<short name>/` and names `_manifest.json`, `raw/`, `raw/1/`, `.gitignore`, `program.json`, `program.md`, `stay.json` and `event.json`, and the raw file names `mail.md`, `page.html`, `script.js`, `document.pdf` and `pasted.txt`

##### Example: the body finds a folder by the archived event

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that a folder belongs to an archived event only by the `event_id` field of its `_manifest.json`, never by its name, the three-step lookup that starts at the state entry's `snapshot`, the sentence that a name already taken by any file or folder gets `-2`, then `-3`, and so on, and the allowlist that makes the short name safe

##### Example: the body fences every snapshot path inside the base

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that every path the skill writes under the base and every `snapshot` pointer it reads resolve inside the base, and that one that does not is reported and not used

##### Example: the body orders the snapshot writes

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, in order, the resolution that works out the snapshot's path without writing, the calendar writes whose source lines name that path, the snapshot written only when a calendar write took effect, and the manifest written last; and exactly once each the sentences that nothing else is written when the `.gitignore` fails, that a run with no write that took effect keeps no snapshot and makes no folder, that a `skipped` create's snapshot follows the event the run then writes to, and that a cancellation adds a reading only when the delete took effect

##### Example: the body keeps the comparison to the report

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the comparison of two readings is reported only and never changes what the conference module's section 6 or the lodging module's section 4 decides, the sentence that a partial correction's structured file is the previous one with the named items replaced, and the sentence that without an earlier reading it holds only the named items, marked `partial`, with no differences reported

##### Example: the body keeps secrets out of the structured files

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the structured files and the manifest hold no value the conference module masks and none of the kinds the lodging module's secrets rule lists, and the sentence that `raw/` holds the source verbatim

##### Example: the body leaves a refused write pending

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that a snapshot that cannot be written is listed as pending while the calendar work goes on and the entry gets no `snapshot`, and the sentence that the report names the events whose source line names a path that was not made

##### Example: the state example carries a snapshot

- **GIVEN** the same file
- **WHEN** the `state/archives.json` example in its body is parsed as JSON
- **THEN** its first entry has a `snapshot` field, and the body says an entry without it works as before, is not back-filled, and gets `snapshot` at the next archive of that source

##### Example: the body leaves existing events' notes alone

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the source line names the snapshot on a single event and on each event of a conference that the run creates, and the sentence that this skill never rewrites an existing event's notes to add or change the path

##### Example: the body lists what the report says about the snapshot

- **GIVEN** the same file
- **WHEN** its Report section is read
- **THEN** it has one item naming the folder and whether it is new, the reading and what differs, the events whose source line does not name the snapshot, the pending parts, and that `raw/` holds the source verbatim

##### Example: only archive-event writes snapshots

- **GIVEN** the same file and `plugin/rules/event-modules.md`
- **WHEN** they are read
- **THEN** the skill says a module run from `/quick-event` or `calendar-management` writes no snapshot, and the index names the requirement "The archived source is kept as a snapshot in the project folder"

##### Example: the body keeps every reading's raw source

- **GIVEN** the same file
- **WHEN** its Source snapshots section is read
- **THEN** it puts each reading's raw source in its own subfolder numbered by its position in `readings` (`raw/1/`, `raw/2/`, …), gives a second file of one kind in one reading `-2`, and records `raw` as the paths under `raw/`
