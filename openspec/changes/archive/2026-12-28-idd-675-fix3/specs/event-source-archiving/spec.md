## MODIFIED Requirements

### Requirement: The archived source is kept as a snapshot in the project folder

For every archive it runs (a single event, a conference program through the conference module, a stay through the lodging module) the skill SHALL keep a snapshot of the source in the user's project folder. A module run from another entry point (`/quick-event`, `calendar-management`) SHALL write no snapshot.

`<base>` is the config's `source_snapshots` value, a path relative to the working directory also when the config was found in a parent directory, or `sources` when no config sets it. `source_snapshots: false` SHALL keep no snapshot: no folder is made and none is read. `source_snapshots_raw: false` SHALL keep the structured files and the manifest and write nothing under `raw/` from then on, a new reading's `raw` being empty and the earlier readings' entries staying. The report SHALL say which of the two applies, and what was written before stays. Another value that is absolute, contains a `..` segment, or resolves (symbolic links followed) outside the working directory SHALL be reported, and no snapshot SHALL be written. Every path the skill writes under the base, every `snapshot` pointer it reads from `state/archives.json`, and every path it reads from a `_manifest.json` (`raw`, `structured`) SHALL resolve inside the base the same way (symbolic links followed, the working directory resolved too); one that does not SHALL be reported and not used.

A folder SHALL belong to what the run archived: the single event, the conference set (its umbrella) or the stay, as §2 or the module resolved it, recorded as `event_id` in its `_manifest.json`; a folder SHALL be matched only by that field, never by its name. The folder SHALL be found in this order: the state entry's `snapshot` when that folder is inside the base and its manifest's `event_id` is the event the run resolved; otherwise a folder under the base whose manifest has that `event_id`, the entry's `snapshot` then corrected (the one whose last reading is the newest when this search finds more than one, the report naming the others); otherwise a new folder `<base>/YYYY-MM-DD_<short name>/`. When the run replaced the event the state entry named (the module made a set's umbrella again), the folder of the replaced event SHALL be used and its manifest's `event_id` SHALL become the new event's: the state entry's folder SHALL serve with the replaced event's id too, and when it does not, the search under the base SHALL look for that id as well before a new folder is made. When that manifest write is refused, the entry's `snapshot` SHALL name the folder that was found all the same; a later run SHALL take that folder although its manifest names an event that is no longer in the calendar, but only when one of its readings has the entry's source as `source`, and the next manifest written there SHALL get the new id. A folder moved after such a refusal is not found again: a new one SHALL be made and the report SHALL say that the folder the entry named is gone. The date is the conference's first day, the stay's check-in day or the single event's start day. The short name is the conference's short name, the property name or the event's title, built from the values as masked for the structured files, with every character other than a Unicode letter or digit, a space, `-`, `_` and `.` replaced by `-`, leading dots and spaces removed, cut to 40 characters, and `source` when nothing is left. A name already taken by any file or folder SHALL get `-2`, then `-3`, and so on.

The folder SHALL hold `_manifest.json` (`event_id`, and `readings`: one entry per read with `read_at` carrying an offset, `source` being the Message-ID of the thread's original notice (for a stay, the read message's own Message-ID), the page's URL without its user name and password, query and fragment, or `none`, `via` one of `mail`, `web page`, `pdf`, `image` and `pasted text`, `assembled`, `raw`, `structured`, `partial` and `applied`), `raw/` with the source as read in one subfolder per reading, numbered by its position in `readings` (`raw/1/`, `raw/2/`, …), or the next free number when that subfolder exists already or the manifest lists a path in it, under names the skill chooses (`mail.md`, `page.html`, `script.js`, `document.pdf`, `image.png` with the image's own type as its extension, `pasted.txt`, a second file of one kind getting `-2`) and never takes from the source, a screenshot that is only in the conversation having no raw file, its reading's `raw` being empty and the report saying so, so a later reading never overwrites an earlier one's source, a `.gitignore` that lists `raw/` (neither written nor needed with `source_snapshots_raw: false`; an existing one is never overwritten; `raw/` is added when missing; reading it back means it holds a line `raw/`; a reading's raw source SHALL NOT be written, inside a git work tree or not, when any part of a path one of its raw files is written to below the folder is a symbolic link, every such path being checked before the first is written; inside a git work tree it SHALL be written only when git answers that its `raw/<n>/` path is ignored and nothing under `raw/` is tracked; a `.gitignore` that is a symbolic link SHALL be neither read nor written, and counts as one that cannot be written; when a reading's raw source is not written for a symbolic link on its path or for git's answer, that reading's `raw` SHALL be empty and the report SHALL say why), and the structured file holding the program, stay or event as read and assembled from the reading's source, the values the events were built from: `program.json` and `program.md` for a conference, `stay.json` for a stay, `event.json` for a single event. The structured files and the manifest SHALL hold no value the conference module masks and none of the kinds the lodging module's secrets rule lists.

A run SHALL have three parts. First the resolution: §1, §2 and every question of the module are settled, which fixes the event, set or stay the run writes to, or that it makes a new one. Then the calendar writes (`create_event`, `update_event`, `delete_event`). Then the snapshot, for the event, set or stay the resolution found or a calendar write created: the folder is found or made, its `.gitignore` written and read back, then the new structured file and `raw/` written, and the manifest last, listing what was written. When the `.gitignore` cannot be written or read back, nothing else of the snapshot SHALL be written. With `source_snapshots_raw: false` the step of the `.gitignore` SHALL be left out, and one that cannot be read or written SHALL stop nothing. A run that found no existing event, set or stay and created none SHALL keep no snapshot, make no folder and say so in the report. An event, set or stay still waiting for an answer about which one the source is SHALL get no snapshot, and the report SHALL say so; a question about one session of a set already fixed SHALL NOT stop the set's snapshot, and the run's other events, sets and stays SHALL keep theirs. A conference run that leaves the set without an umbrella under the program's marker SHALL keep no snapshot and say so. A run that found one SHALL keep a reading also when it wrote nothing to the calendar, with `applied` true when at least one calendar write to that snapshot's own event, set or stay took effect and false when none did or there was none; a cancellation whose delete still waits for the user's answer SHALL keep no reading. A create that answers `skipped` hands back an existing event, and the snapshot SHALL follow the module's own verdict on it: a conference session the module answers unchanged for SHALL be part of the set's snapshot and every case it counts as kept SHALL be left out of it; a stay the lodging module takes as this stay (the same reservation number, the same stay as the user confirms, or an adopted event) SHALL get the snapshot and any other returned event none; a single event that answers `skipped` SHALL get no snapshot; each case left out SHALL be said in the report. When a write of the snapshot is refused, the files already written SHALL stay and the manifest SHALL list only those.

Reading the same source again, also when every change is kept or declined, SHALL use the folder found as above: a reading is appended, and the report lists what differs between the two. A file the manifest lists SHALL NOT be renamed or overwritten: the first reading's structured files have the plain names, and a later reading's carry its position in `readings` (`program-2.json`), or the next free number when that name is taken, by a file in the folder or by an entry of the manifest whose file may be gone; the newest version is the structured file of the latest reading that lists one, a later reading that lists none being named in the report. These names are for the files a run writes; a name an earlier version gave stays as the manifest lists it. The files a run wrote that no manifest lists, because its write was refused, SHALL be named in the report. A manifest that is not JSON (a run cut off while it was written) SHALL be reported, its folder left as it is and passed over in the search (another folder of the event SHALL be used when the search finds one, and a new one made only when it finds none), and a path in a manifest that leads out of its own folder SHALL be reported and not used. For a partial correction the structured file SHALL be the newest version with the named items replaced, so the comparison lists only the named items that changed; when no reading lists a structured file, whether or not there are earlier readings, it SHALL hold only the named items, with its reading marked `partial` and no differences reported; a correction built on the structured file of a `partial` reading SHALL be marked too, until a structured file is written from a reading of the whole source, since corrections do not say that together they name every item. A first reading, a reading with no earlier structured file to compare with, and a reading compared with a `partial` one SHALL report no differences. The comparison SHALL NOT change any decision of the conference module's section 6 or of the lodging module's section 4.

The `state/archives.json` entry SHALL gain `snapshot`, the folder's path relative to the working directory. An entry without it SHALL work as before and SHALL NOT be back-filled for readings that happened before; the next archive of that source SHALL write a snapshot and set `snapshot`. The source line SHALL name no snapshot: the snapshot is found from an event through its state entry's `snapshot`, or as the folder under the base whose manifest has the event's id (for a conference session, its umbrella's) as `event_id`, which also works for a source with no identifier; a stay's notes SHALL stay as the lodging module writes them. When the snapshot cannot be written (the user's permission settings refuse it, nobody can approve it, or the path was refused), the calendar work SHALL go on, the report SHALL list the snapshot as pending, the entry SHALL get no `snapshot`, and one it already has SHALL stay or name the folder the search found.

The report SHALL name the folder and whether it is new, which reading this is and what differs from the previous one, whether the calendar writes to the snapshot's own item took effect, and any part that is pending and why; when this reading is the first whose raw source was written to its folder it SHALL say that `raw/` holds the source verbatim, and when the raw source was not written it SHALL say why.

#### Scenario: A conference program read from a web page

- **GIVEN** a config with `source_snapshots: program` and a conference whose program exists only in a page's script
- **WHEN** the program is archived through the conference module for the first time
- **THEN** `program/<first day>_<short name>/` holds `_manifest.json` with the umbrella's id as `event_id` and the page URL as the reading's `source`, `raw/1/page.html` or `raw/1/script.js`, `.gitignore` with `raw/`, `program.json` and `program.md`; the `state/archives.json` entry carries `snapshot`

#### Scenario: The revised program arrives in a new mail

- **GIVEN** a snapshot folder whose manifest's `event_id` is a conference set's umbrella
- **WHEN** a revised program from a new thread is archived and the conference module finds that set
- **THEN** the same folder gets a second reading whose `source` is the new thread's Message-ID and whose raw source is under a new subfolder of `raw/`, the new program is a new structured file beside the earlier ones, both named by the rules above, the report lists what changed, and the module's section 6 decides as it would without the snapshot

#### Scenario: A revised program whose changes are all declined

- **GIVEN** a snapshot folder of a conference set
- **WHEN** a revised program is archived and the user declines every change, so no calendar write takes effect
- **THEN** the folder gets a new reading with `applied` false, its new structured file, named by the rules above, is the revised program as assembled, and the report lists what differs from the previous reading

#### Scenario: A partial correction

- **GIVEN** a snapshot of a full program
- **WHEN** a message that moves one session is archived as a partial correction
- **THEN** the new structured file is the newest version with that session replaced, and the report lists only that session as changed

#### Scenario: A source archived before snapshots existed

- **GIVEN** a `state/archives.json` entry without `snapshot` for a conference set
- **WHEN** a correction of that conference is archived
- **THEN** a snapshot folder is made, its `program.json` holds only the corrected items and its reading is marked `partial`, the report lists no differences, and the entry gets `snapshot`

#### Scenario: Two different events share a name

- **GIVEN** a folder `sources/2026-12-09_ARS/` that already exists, whatever it holds
- **WHEN** a source with the same first day and short name is archived for a new event
- **THEN** its snapshot is `sources/2026-12-09_ARS-2/`

#### Scenario: The write is refused

- **GIVEN** raw sources are kept, and the user's permission settings refuse the write of the snapshot's `.gitignore`
- **WHEN** a notice is archived
- **THEN** the event is created as before, nothing else of the snapshot is written, the report lists the snapshot as pending, and the state entry has no `snapshot`

#### Scenario: The raw source is turned off

- **GIVEN** `source_snapshots_raw: false`, and permission settings that refuse the write of a `.gitignore`
- **WHEN** a notice is archived
- **THEN** the structured file and the manifest are written, the reading's `raw` is empty, no `.gitignore` is read or written, nothing is written under `raw/`, and the state entry has the folder as `snapshot`

#### Scenario: A question about which event the source is waits

- **GIVEN** a revised program whose set-level question is still unanswered
- **WHEN** it is archived and nobody can answer
- **THEN** no snapshot is kept and the report says so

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
- **THEN** it contains `<source_snapshots>/YYYY-MM-DD_<short name>/` and names `_manifest.json`, `raw/`, `raw/1/`, `.gitignore`, `program.json`, `program.md`, `stay.json` and `event.json`, and the raw file names `mail.md`, `page.html`, `script.js`, `document.pdf`, `image.png` and `pasted.txt`

##### Example: the body finds a folder by the archived event

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that a folder belongs to an archived event only by the `event_id` field of its `_manifest.json`, never by its name, the three-step lookup that starts at the state entry's `snapshot`, the sentence that a name already taken by any file or folder gets `-2`, then `-3`, and so on, and the allowlist that makes the short name safe

##### Example: the body fences every snapshot path inside the base

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that every path the skill writes under the base, every `snapshot` pointer it reads and every path it reads from a `_manifest.json` resolve inside the base, and that one that does not is reported and not used

##### Example: the body orders the snapshot writes

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, in order, the resolution, the calendar writes, the snapshot for the event, set or stay the resolution found or a write created, the `.gitignore` before the new structured file and `raw/`, and the manifest written last; and exactly once each the sentences that nothing else is written when the `.gitignore` fails, that a run that found and created nothing keeps no snapshot, that an event, set or stay still waiting for an answer about which one the source is gets no snapshot while a question about one session of a fixed set does not stop the set's, that a conference run without an umbrella keeps no snapshot, what `applied` means, and how a `skipped` create's returned event is treated for a conference session, a stay and a single event

##### Example: the body keeps the comparison to the report

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the comparison of two readings is reported only and never changes what the conference module's section 6 or the lodging module's section 4 decides, the sentence that a partial correction's structured file is the newest version with the named items replaced, and the sentence that without an earlier reading it holds only the named items, marked `partial` until a reading holds the whole source, with no differences reported

##### Example: the body keeps secrets out of the structured files

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the structured files and the manifest hold no value the conference module masks and none of the kinds the lodging module's secrets rule lists, and the sentence that `raw/` holds the source verbatim

##### Example: the body leaves a refused write pending

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that a snapshot that cannot be written is listed as pending while the calendar work goes on and the entry gets no `snapshot`, and the sentence that the files already written stay and the manifest, written last, lists only those

##### Example: the state example carries a snapshot

- **GIVEN** the same file
- **WHEN** the `state/archives.json` example in its body is parsed as JSON
- **THEN** its first entry has a `snapshot` field, and the body says an entry without it works as before, is not back-filled, and gets `snapshot` at the next archive of that source

##### Example: the source line names no snapshot

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the sentence that the source line names no snapshot and that the snapshot is found through the state entry's `snapshot` or as the folder whose manifest has the event's id as `event_id`, and nowhere a source line ending with a snapshot path or the sentence that a source line can name the snapshot

##### Example: the body lists what the report says about the snapshot

- **GIVEN** the same file
- **WHEN** its Report section is read
- **THEN** it has one item naming the folder and whether it is new, the reading and what differs, whether the calendar writes to the snapshot's own item took effect, the pending parts, and, when this reading is the first whose raw source was written to its folder, that `raw/` holds the source verbatim, or why the raw source was not written

##### Example: only archive-event writes snapshots

- **GIVEN** the same file and `plugin/rules/event-modules.md`
- **WHEN** they are read
- **THEN** the skill says a module run from `/quick-event` or `calendar-management` writes no snapshot, and the index names the requirement "The archived source is kept as a snapshot in the project folder"

##### Example: the body keeps every reading's raw source

- **GIVEN** the same file
- **WHEN** its Source snapshots section is read
- **THEN** it puts each reading's raw source in its own subfolder numbered by its position in `readings` (`raw/1/`, `raw/2/`, …), gives a second file of one kind in one reading `-2`, and records `raw` as the paths under `raw/`

##### Example: the body states the stay source, the gitignore check and a pending cancellation

- **GIVEN** `plugin/skills/archive-event/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains, exactly once each, that a stay's reading names the read message's own Message-ID, that whether git ignores the raw source is asked of git itself before any raw file is written, and that a cancellation whose delete still waits for the user's answer keeps no reading

##### Example: every source line ends at its subject

- **GIVEN** the same file
- **WHEN** every line that starts with `來源：` is read
- **THEN** each ends with `」`, so no source line carries a snapshot path, and the notes of the lodging module's example are, whole, the ones written in the test, with one `Source:` line and only the marker after it, and no line of it that shows a `Source:` line speaks of a snapshot

##### Example: the body turns the snapshot or its raw source off

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, the paragraph on `source_snapshots: false` and `source_snapshots_raw: false`, and its config example names `default_calendar`, `source_snapshots` and `source_snapshots_raw` and no other field

##### Example: a listed file keeps its name

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once, that a file the manifest lists is never renamed or overwritten and how a later reading's files are named, the paragraph on a second reading is, whole, the one written in the test, and the only other sentences of the snapshot section that speak of moving, renaming or copying are the ones written there

##### Example: the folder of a replaced event, and of two

- **GIVEN** the same file
- **WHEN** its body is read
- **THEN** it contains, exactly once each, which folder is used when more than one has the event's id, and that the folder of a replaced event is used with the new event's id

##### Example: the limits of the writes

- **GIVEN** `plugin/skills/archive-event/SKILL.md`
- **WHEN** it is read
- **THEN** it contains, exactly once each, the paragraph on the limits of the writes (a path replaced after its check, a hard-linked `.gitignore`, a screenshot that is no file, a manifest cut short, a path that leads out of its folder) and that a page's URL is kept without its user name and password
