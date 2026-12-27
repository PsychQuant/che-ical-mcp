## MODIFIED Requirements

### Requirement: create_calendar can name the account

`create_calendar` SHALL accept an optional `calendar_source`, the account's title as `list_calendars` returns it in `source`. Without it the calendar or list SHALL go into the default account, as before. A value that is not a string, JSON null included, SHALL be refused, so that a missing value does not become a write into the default account. With it, the account SHALL be the one whose title equals the value, or, when none does, the one whose title equals it after both are made lowercase, as the other tools compare titles. When several accounts match, those that hold no calendar of the requested kind SHALL be left out, and when that does not leave one account the call SHALL be refused. A value that matches no account SHALL be refused, and the empty string SHALL be refused also when an account has an empty title. Each of these refusals SHALL happen before anything is written and SHALL contain no account title except the caller's own value.

With `calendar_source`, a calendar of the same title and kind SHALL count as already existing only when it is in the chosen account.

When the store refuses the new calendar because the account takes no new calendars or no calendars of that kind, the answer SHALL say that this account does not accept it and that the save was refused, with the EventKit error code. When it cannot be checked whether a refused reminder list was saved, the answer SHALL stay the one that says so, with the same code.

When a save into a named account reports no error, the answer SHALL be "created" only when a new store, read after the save, shows the calendar in the account chosen at the start of the call. Otherwise it SHALL say that the calendar could not be seen there and to look at `list_calendars` before trying again, and no undo entry SHALL be recorded; what was saved SHALL NOT be removed, and the next read SHALL ask for a refresh as after any save that returned. A reminder list whose save reported an error and which a new store then shows as saved SHALL be answered as created without a second look, unless that store does not show it in the account chosen at the start of the call, whatever account the server's own copy of the list names, which SHALL be answered like a calendar that could not be seen.

#### Scenario: The account is chosen by its title

- **WHEN** `create_calendar` is called with a `calendar_source`
- **THEN** the calendar goes into the account that value selects, or the call is refused before the save and nothing is written, or the answer says that the calendar could not be seen there

##### Example: which account a value selects

| Accounts (title, holds a calendar of the kind) | calendar_source | Result |
|---|---|---|
| iCloud yes, Google yes | iCloud | iCloud |
| iCloud yes, Google yes | icloud | iCloud |
| work yes, Work yes | Work | Work |
| iCloud yes, Google yes | Exchange | refused, no account matches |
| iCloud yes | (empty) | refused, no account matches |
| iCloud yes, (empty title) yes | (empty) | refused, no account matches |
| Google yes, Google no | Google | the one that holds a calendar of the kind |
| Google yes, Google yes | Google | refused, 2 accounts match |
| Google no, Google no | Google | refused, 2 accounts match |

#### Scenario: The same title exists in another account

- **WHEN** `create_calendar` names an account and a calendar of the same title and kind is in another account only
- **THEN** it is not taken as existing

##### Example: where a title counts as existing

| Calendar titled A is in | calendar_source | Existing |
|---|---|---|
| Google | iCloud | no |
| iCloud | iCloud | yes |
| Google | (none) | yes |

#### Scenario: The account takes no new calendar

- **WHEN** the save is refused with an EventKit error that says the account takes no new calendar or none of that kind
- **THEN** the answer says so, and any other error is answered as before

##### Example: which refusals are explained

| EventKit error | Kind | The answer |
|---|---|---|
| 17 (the account allows no calendar to be added) | event | this account does not accept a new calendar, eventkit_error_17 |
| 24 (the account allows no reminders) | reminder | this account does not accept a new reminder list, eventkit_error_24 |
| 1 (no calendar) | reminder | unchanged |

#### Scenario: The save reports no error and the calendar is not there

- **WHEN** `create_calendar` names an account and the save reports no error
- **THEN** the answer is "created" only when a new store shows the calendar in that account

##### Example: what is answered as created

| A new store shows | Answered as created |
|---|---|
| the calendar as saved | yes |
| no calendar | no |
| the calendar in another account | no |
| nothing readable | no |
