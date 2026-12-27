## MODIFIED Requirements

### Requirement: Routing rules are user-defined kinds with a required calendar and includes

A `calendar_routing` block SHALL be a list of rules. Each rule SHALL have a `kind` name chosen by the user, a `calendar` naming the destination calendar, and an `includes` value that is a non-empty description of the events the kind covers. A rule SHALL accept an optional `source` naming the account that holds the calendar, for the case where the same calendar name exists in more than one account, and an optional `calendar_id`, the `id` that `list_calendars` returns, for the case where one account holds two calendars of that name. `calendar` SHALL stay required beside a `calendar_id`: it is the name the report shows, and the name the calendar with that `id` must have. The plugin SHALL NOT define a fixed set of kind names. An unknown key SHALL be reported and ignored.

#### Scenario: A valid rule set is read

- **GIVEN** a config with rules `conference_schedule` (calendar `Conference`) and `travel` (calendar `旅遊`), each with a non-empty `includes`
- **WHEN** an event is created
- **THEN** both rules are available for classification

#### Scenario: A rule without includes is invalid

- **GIVEN** a `calendar_routing` entry has a `calendar` but an empty or missing `includes`
- **WHEN** an event is created
- **THEN** the run's report names the invalid entry, the whole `calendar_routing` block is ignored, and the other fields of the file still apply

#### Scenario: A rule without calendar is invalid

- **GIVEN** a `calendar_routing` entry has an `includes` but no `calendar`
- **WHEN** an event is created
- **THEN** the same reporting and ignoring applies as for a missing `includes`

#### Scenario: An unknown key is reported and ignored

- **GIVEN** a rule carries a key the plugin does not define, such as `when`
- **WHEN** an event is created
- **THEN** the report names the key, the key has no effect, and the rule is otherwise used

#### Scenario: The rule file covers a calendar id

- **WHEN** an entry point reads `plugin/rules/calendar-routing.md`
- **THEN** the file shows `calendar_id` as an optional key of a rule and says that `calendar` stays required beside it

##### Example: what the rule file says of the id

| The file contains |
|---|
| `calendar_id: "<id>"` |
| `calendar` stays required beside it |

### Requirement: A named calendar that does not exist is reported, never created

When the calendar named by the matched rule does not exist, the plugin SHALL report this and ask the user how to proceed. It SHALL NOT create the calendar. When the rule carries a `source`, the plugin SHALL look for the calendar in that account only. Only event calendars SHALL be destinations; a reminder list is none, whatever its name or `id`. When the rule carries a `calendar_id`, the event calendar with that `id` SHALL be used; when no event calendar has it, or its name is not the rule's, or the rule has a `source` and the calendar's account is another, the plugin SHALL report this and ask, as for a missing calendar, and SHALL NOT fall back to the name. The create call SHALL carry the rule's `calendar` and `source` beside the `calendar_id`, so that the tool compares them when it writes. When more than one calendar matches a rule without a `calendar_id`, the plugin SHALL ask which one, and SHALL NOT pick one.

#### Scenario: The calendar is missing

- **GIVEN** rule `travel` names calendar `旅遊` and no calendar by that name exists
- **WHEN** an event matches `travel`
- **THEN** the plugin reports the missing calendar and asks, and no calendar is created

#### Scenario: The same name exists in two accounts

- **GIVEN** rule `conference_schedule` names calendar `Conference` with `source: iCloud`, and a calendar named `Conference` also exists in another account
- **WHEN** an event matches `conference_schedule`
- **THEN** the event is created in the iCloud calendar

#### Scenario: The rule file covers a missing or doubled calendar

- **WHEN** an entry point reads `plugin/rules/calendar-routing.md`
- **THEN** the file says which calendars are candidates, what is compared, when to ask, and what the create call carries

##### Example: what the rule file says of the lookup

| Case | The file says |
|---|---|
| candidates | event calendars only; a reminder list is not a destination |
| the rule has no `source` | it is not compared by account |
| no event calendar has the `id`, or it does not match the rule | ask, and do not fall back to the name |
| more than one calendar matches a rule without a `calendar_id` | ask which one |
| the create call | carries the `calendar_id`, the rule's `calendar` and its `source` |
