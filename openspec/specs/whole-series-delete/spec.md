# whole-series-delete Specification

## Purpose

How `delete_event` and `delete_events_batch` with span `all` remove a recurring series whose first occurrence was deleted, so that no occurrence edited on its own is left behind.

## Requirements

### Requirement: A whole-series delete removes the edited occurrences on their own

When `delete_event` with span `all`, or a row of `delete_events_batch` with span `all`, deletes a recurring series from its earliest unedited occurrence because the series' first occurrence was deleted, it SHALL list the series, remove the earliest unedited occurrence with everything after it, and then remove each listed occurrence that was edited on its own and is still there. When the series can no longer be found or listed at this point, the delete SHALL remove nothing and fail. When the first removal fails, the delete SHALL fail with that error and SHALL NOT remove the edited occurrences. When edited occurrences could not be removed, the delete SHALL be recorded for undo and SHALL fail, or its row SHALL count as failed, with a message that gives their number.

#### Scenario: The series was moved after an occurrence was edited

- **GIVEN** an occurrence edited on its own, whose identifier still names its day from before the whole series was moved
- **WHEN** the whole series is deleted from its earliest unedited occurrence
- **THEN** the edited occurrence is removed when it is still there afterwards, whatever day it starts on and whatever day its identifier names

##### Example: what is removed after the earliest unedited occurrence

The earliest unedited occurrence starts on day 10.

| Occurrence | Starts on | Day in its identifier | Still there after the first removal | Removed on its own |
|---|---|---|---|---|
| edited | day 9 | day 11 | yes | yes |
| edited | day 12 | day 12 | no | no |
| edited | day 13 | day 14 | yes | yes |
| unedited | day 11 | none | yes | no |

#### Scenario: A removal fails

- **WHEN** one of the removals fails
- **THEN** a failure of the first one ends the delete, and after a failure of an edited occurrence the others are still removed and the number of those left is given

##### Example: which removal fails

The edited occurrences of day 9 and day 13 are still there after the first removal.

| Fails | Removed | Result |
|---|---|---|
| day 10 and after | nothing | the delete fails with that error |
| day 9 | day 10 and after, day 13 | 1 occurrence left |
| day 9 and day 13 | day 10 and after | 2 occurrences left |
| none | day 10 and after, day 9, day 13 | none left |

#### Scenario: Occurrences are left

- **WHEN** 2 edited occurrences could not be removed
- **THEN** the message says that the series was deleted, that 2 occurrences are still in the calendar, and how to delete them

##### Example: the message names the number and the way

- **GIVEN** 2 edited occurrences are left
- **THEN** the message contains `The series was deleted, but 2 occurrence(s) edited on their own could not be removed` and `Delete each one with delete_event, span 'this' and its own id from list_events`
