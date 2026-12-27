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

#### Scenario: A rule names its calendar by id

- **GIVEN** rule `travel` has `calendar: 旅遊` and a `calendar_id`
- **WHEN** an event matches `travel`
- **THEN** the event is created with that `calendar_id`

No executable check: this is what a model does after it reads `plugin/rules/calendar-routing.md`, and the repository has no harness that runs a model with that rule and stand-in tools. `CalendarRoutingIDDocsTests` pins the sentences of the rule.

### Requirement: A named calendar that does not exist is reported, never created

When the calendar named by the matched rule does not exist, the plugin SHALL report this and ask the user how to proceed. It SHALL NOT create the calendar. When the rule carries a `source`, the plugin SHALL look for the calendar in that account only. Only event calendars SHALL be destinations; a reminder list is none, whatever its name or `id`. When the rule carries a `calendar_id`, the event calendar with that `id` SHALL be used; when no event calendar has it, or its name is not the rule's, or the rule has a `source` and the calendar's account is another, the plugin SHALL report this and ask, as for a missing calendar, and SHALL NOT fall back to the name. When more than one calendar matches a rule without a `calendar_id`, the plugin SHALL ask which one, and SHALL NOT pick one.

#### Scenario: The calendar is missing

- **GIVEN** rule `travel` names calendar `旅遊` and no calendar by that name exists
- **WHEN** an event matches `travel`
- **THEN** the plugin reports the missing calendar and asks, and no calendar is created

#### Scenario: The same name exists in two accounts

- **GIVEN** rule `conference_schedule` names calendar `Conference` with `source: iCloud`, and a calendar named `Conference` also exists in another account
- **WHEN** an event matches `conference_schedule`
- **THEN** the event is created in the iCloud calendar

#### Scenario: One account holds two calendars of the name

- **GIVEN** rule `travel` names calendar `旅遊` with no `calendar_id`, and one account holds two calendars titled `旅遊`
- **WHEN** an event matches `travel`
- **THEN** the user is asked which calendar, and is told that a `calendar_id` in the rule settles it

#### Scenario: The id of a rule belongs to no calendar

- **GIVEN** rule `travel` has a `calendar_id` that no calendar has
- **WHEN** an event matches `travel`
- **THEN** the plugin reports it and asks, and does not use another calendar named `旅遊`

No executable check: this is what a model does after it reads `plugin/rules/calendar-routing.md`, and the repository has no harness that runs a model with that rule and stand-in tools. `CalendarRoutingIDDocsTests` pins the sentences of the rule.
