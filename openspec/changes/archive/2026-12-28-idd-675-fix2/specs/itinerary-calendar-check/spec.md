## MODIFIED Requirements

### Requirement: The check reads a snapshot's structured file, never its raw source

A file under `raw/<number>/` SHALL NOT be read when the folder that holds `raw/` has a `_manifest.json`, or a `.gitignore` with a line `raw/`, whatever the config says at that time. In its place the check SHALL read that `_manifest.json` and the `.json` file that the latest reading with a `.json` file in `structured` lists, and no file it does not list. That file's real path SHALL be inside the snapshot's own folder and outside its `raw/`. When it was read, the raw file SHALL count as read for a full check. To recognise the snapshot the check SHALL read only the `.gitignore` and the `_manifest.json` of the folder that holds `raw/`. Without a manifest, without such a file, or when it cannot be read, the raw file SHALL count as not read, so the check gives no all-clear, and the report SHALL name the snapshot as unfinished.

#### Scenario: A raw file of a source snapshot is among the changed files

- **WHEN** a changed file, or a file the user names, is `raw/<number>/…` of a source snapshot
- **THEN** its content is not read, the facts come from the structured file the snapshot's manifest lists last, and without one the report says that the snapshot is unfinished and gives no all-clear

##### Example: the check's text on snapshots

- **GIVEN** `plugin/skills/itinerary-check/SKILL.md`
- **WHEN** it is read
- **THEN** it contains, exactly once each, how a raw file is recognised (also after snapshots were turned off), what is read in its place, how it counts for a full check, and the `.gitignore`, the manifest and the structured file among the files the check reads
