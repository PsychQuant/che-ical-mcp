# event-modules-skill Specification

## Purpose

Defines the plugin skill `event-modules`, whose description is written as trigger phrases so that a conference program or a stay booking reaches the event modules. The skill points to the module contracts in `rules/`, checks for a routing config before events are built, and pre-approves read tools only.

## Requirements

### Requirement: The plugin ships a trigger skill for the event modules

The plugin SHALL ship a skill named `event-modules` at `plugin/skills/event-modules/SKILL.md`. Its frontmatter `description` SHALL name the inputs it is for with each term of this closed list: `program`, `議程`, `プログラム`, `スケジュール` and `booking confirmation`. The description SHALL state the boundary with the neighbouring skills by naming `quick-event`, `archive-event` and `itinerary-check`, and SHALL state that a single meeting with one start time is not an input of this skill.

#### Scenario: A program or a stay booking reaches the skill

- **WHEN** a user hands over a conference program written in Chinese, Japanese or English, or a hotel booking confirmation
- **THEN** the terms of the skill's description match the input, so the skill list itself leads to the event modules

##### Example: the description names a program and a stay booking

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its frontmatter `description` is read
- **THEN** it contains each of `program`, `議程`, `プログラム`, `スケジュール` and `booking confirmation`

#### Scenario: The boundary with the neighbouring skills is stated

- **WHEN** the description is read next to the descriptions of `quick-event`, `archive-event` and `itinerary-check`
- **THEN** each of the three names appears in a sentence that says which input stays with that skill

##### Example: the description marks the boundary with the neighbouring skills

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its frontmatter `description` is read
- **THEN** it contains each of `quick-event`, `archive-event` and `itinerary-check`

---
### Requirement: The skill points to the module contracts and restates none of them

The skill body SHALL link to `rules/event-modules.md`, `rules/modules/conference.md` and `rules/modules/lodging.md`. The skill body SHALL NOT contain a marker line prefix of the modules: `conference-module:`, `conference-module-item:` or `lodging-module:`. The skill SHALL NOT create, update or delete an event itself; the skill body SHALL name the entry points that build events: `archive-event`, `quick-event` and the create workflow of `calendar-management`.

#### Scenario: The body links the index and both contracts

- **WHEN** the skill body is read
- **THEN** it links to the shared index and to both module contracts, so the contracts stay the single source

##### Example: the body links the index and both module contracts

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains each of `rules/event-modules.md`, `rules/modules/conference.md` and `rules/modules/lodging.md`

#### Scenario: The body copies no layout or dedup rule

- **WHEN** the skill body is read
- **THEN** it holds none of the marker line prefixes that the modules use for dedup and updates

##### Example: the body carries no module marker line

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains none of `conference-module:`, `conference-module-item:` and `lodging-module:`

#### Scenario: Event creation stays with the existing entry points

- **WHEN** the skill body says how events are built
- **THEN** it names the entry points that already apply the modules and does not call a create tool itself

##### Example: the body hands event creation to the existing entry points

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains each of `archive-event`, `quick-event` and `calendar-management`, and it contains no `create_event` call instruction

---
### Requirement: The skill checks for a routing config before events are built

Before it points the model at an entry point, the skill SHALL run `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh`. When that command exits 1, the skill SHALL tell the user, before any event is created, that the events of the modules are not routed to a calendar by rule, and SHALL offer to write a `calendar_routing` config. The skill SHALL NOT fall back to a default calendar without saying so.

#### Scenario: No config applies

- **GIVEN** no `.claude/.ical/config.yaml` applies to the working directory
- **WHEN** the skill runs the finder and it exits 1
- **THEN** the user is told, before any event is created, that events are not routed to a calendar by rule, and is offered a `calendar_routing` config

##### Example: the body runs the finder and states what exit 1 means

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** its body is read
- **THEN** it contains the command `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh`, the words `exits 1`, and `calendar_routing`

---
### Requirement: The skill pre-approves read tools only

The skill's frontmatter `allowed-tools` SHALL list only the read tools `list_calendars`, `list_events` and `search_events` of the calendar server, under both the `mcp__che-ical-mcp__` and the `mcp__plugin_che-ical-mcp_ical__` prefixes, and one `Bash` entry scoped to `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *`. It SHALL NOT list `create_event`, `update_event`, `delete_event`, `move_events_batch`, `Write`, `Edit`, `Read` or a bare `Bash`.

#### Scenario: Loading the skill pre-approves no write

- **WHEN** the skill is loaded in a turn that also reads an untrusted program or mail
- **THEN** no tool that writes an event or a file is pre-approved by the skill

##### Example: no write tool is pre-approved

- **GIVEN** the file `plugin/skills/event-modules/SKILL.md`
- **WHEN** the entries of its `allowed-tools` are listed
- **THEN** none of them is `create_event`, `update_event`, `delete_event`, `move_events_batch`, `Write`, `Edit`, `Read` or a bare `Bash`, and the only `Bash` entry is the scoped finder command

---
### Requirement: The plugin documents list the skill

`plugin/CLAUDE.md` SHALL name `event-modules` in its Skills section, `plugin/README.md` SHALL name it in its Skills table, `plugin/rules/event-modules.md` SHALL name it in a sentence that points to the skill, and `plugin/CHANGELOG.md` SHALL have an entry that names it and marks the change as plugin shell only.

#### Scenario: A reader finds the skill from the plugin documents

- **WHEN** a reader opens the plugin overview, the README or the shared index of the event modules
- **THEN** each of them names the skill

##### Example: the plugin documents name the skill

- **GIVEN** the files `plugin/CLAUDE.md`, `plugin/README.md`, `plugin/rules/event-modules.md` and `plugin/CHANGELOG.md`
- **WHEN** each file is read
- **THEN** each contains `event-modules`, and `plugin/CHANGELOG.md` also contains `plugin shell only` in the same entry
