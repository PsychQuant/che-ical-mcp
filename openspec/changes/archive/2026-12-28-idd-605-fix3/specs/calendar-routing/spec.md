## MODIFIED Requirements

### Requirement: A named calendar that does not exist is reported, never created

When the calendar named by the matched rule does not exist, the plugin SHALL report this and ask the user how to proceed. It SHALL NOT create the calendar. When the rule carries a `source`, the plugin SHALL look for the calendar in that account only. Only event calendars SHALL be destinations; a reminder list is none, whatever its name or `id`. When the rule carries a `calendar_id`, the event calendar with that `id` SHALL be used; when no event calendar has it, or its name is not the rule's, or the rule has a `source` and the calendar's account is another, the plugin SHALL report this and ask, as for a missing calendar, and SHALL NOT fall back to the name. The create call SHALL carry the rule's `calendar` and `source` beside the `calendar_id`, so that the tool compares them when it writes. A create refused because the calendar is not found or does not match SHALL be asked about in the same way; any other error SHALL be reported as the error it is. When more than one calendar matches a rule without a `calendar_id`, the plugin SHALL ask which one, SHALL say that a `calendar_id` in the rule settles it, and SHALL NOT pick one.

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
| more than one calendar matches a rule without a `calendar_id` | ask which one, and say that a `calendar_id` settles it |
| the create call | carries the `calendar_id`, the rule's `calendar` and its `source` |
| the create call fails for another reason | the error is reported as it is |
