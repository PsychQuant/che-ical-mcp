# whole-series-delete Specification

## Purpose

How `delete_event` and `delete_events_batch` with span `all` remove a recurring series whose first occurrence was deleted, so that no occurrence edited on its own is left behind.

## Requirements

### Requirement: A whole-series delete removes the occurrences its first removal leaves

When `delete_event` with span `all`, or a row of `delete_events_batch` with span `all`, deletes a recurring series from its earliest unedited occurrence because the series' first occurrence was deleted, it SHALL list the series, remove the earliest unedited occurrence with everything after it, and then remove each listed occurrence that is still there and was edited on its own or has the series' own identifier. An unedited event listed under another identifier SHALL NOT be removed by this step. When the series can no longer be found, or nothing of it is listed, the delete SHALL remove nothing and fail. When the first removal fails, the delete SHALL fail with that error and remove nothing else. When occurrences could not be removed, the delete SHALL be recorded for undo without them and SHALL fail, or its row SHALL count as failed, with a message that gives their number.

#### Scenario: The series was moved after an occurrence was edited

- **GIVEN** an occurrence edited on its own, whose identifier still names its day from before the whole series was moved
- **WHEN** the whole series is deleted from its earliest unedited occurrence
- **THEN** the edited occurrence is removed when it is still there afterwards, whatever day it starts on and whatever day its identifier names

##### Example: what is removed after the earliest unedited occurrence

The earliest unedited occurrence starts on day 10. Whether an occurrence is still there is asked after the first removal.

| Occurrence | Starts on | Day in its identifier | Still there | Removed on its own |
|---|---|---|---|---|
| edited | day 9 | day 11 | yes | yes |
| unedited | day 10 | none | no | no |
| unedited | day 11 | none | yes | yes |
| edited | day 12 | day 12 | no | no |
| edited | day 13 | day 14 | yes | yes |
| unedited, under another identifier | day 14 | none | yes | no |

#### Scenario: Nothing is listed

- **WHEN** the series can no longer be found, or its listing is empty, before the first removal
- **THEN** the delete fails with the error for an event that is not found, and removes nothing

##### Example: a missing and an empty listing

| Listing | Removed | Error |
|---|---|---|
| none | nothing | not found |
| empty | nothing | not found |

#### Scenario: A removal fails

- **WHEN** one of the removals fails
- **THEN** a failure of the first one ends the delete with its error, and after a later failure the other occurrences are still removed and those left are given

##### Example: which removal fails

The edited occurrences of day 9 and day 13 are still there after the first removal.

| Fails | Removed | Result |
|---|---|---|
| day 10 and after | nothing | the delete fails with that error |
| day 9 | day 10 and after, day 13 | day 9 left |
| day 9 and day 13 | day 10 and after | day 9 and day 13 left |
| none | day 10 and after, day 9, day 13 | none left |

#### Scenario: Occurrences are left

- **WHEN** occurrences could not be removed
- **THEN** the message says that the series was deleted, how many occurrences are still in the calendar and how to delete them, and the undo record holds neither them nor their days

##### Example: the message names the number and the way

- **GIVEN** 2 occurrences are left
- **THEN** the message contains `The series was deleted, but 2 of its occurrences could not be removed` and `Delete each one with delete_event, span 'this' and its own id from list_events`

##### Example: the undo record leaves out what is left

The record holds unedited occurrences on day 12 and day 13, edited occurrences that start on day 9 and day 12, and an edited one that starts on day 14 whose recorded day is outside the record's window.

| Left | Unedited in the record | Edited in the record | Edited outside the window |
|---|---|---|---|
| nothing | day 12, day 13 | day 9, day 12 | day 14 |
| the edited one of day 12 | day 12, day 13 | day 9 | day 14 |
| the unedited one of day 13 and the edited one of day 14 | day 12 | day 9, day 12 | none |
