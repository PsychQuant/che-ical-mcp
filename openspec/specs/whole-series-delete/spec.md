# whole-series-delete Specification

## Purpose

How `delete_event` and `delete_events_batch` with span `all` remove a recurring series whose first occurrence was deleted, so that no occurrence edited on its own is left behind.

## Requirements

### Requirement: A whole-series delete removes the edited occurrences before its starting point

When `delete_event` with span `all`, or a row of `delete_events_batch` with span `all`, deletes a recurring series from its earliest unedited occurrence because the series' first occurrence was deleted, it SHALL also remove each listed occurrence of the series that was edited on its own and starts before that one. These removals SHALL be saved together with the removal of the earliest unedited occurrence and everything after it. When one of the removals fails, the server SHALL drop the removals of this delete that are not saved yet, and the delete SHALL fail with that error.

#### Scenario: The series was moved after an occurrence was edited

- **GIVEN** an occurrence edited on its own, whose identifier still names its day from before the whole series was moved
- **WHEN** the whole series is deleted from its earliest unedited occurrence
- **THEN** the occurrence is removed when it starts before the earliest unedited occurrence, whatever day its identifier names

##### Example: edited occurrences by their start

The earliest unedited occurrence starts on day 10.

| Occurrence | Starts on | Day in its identifier | Removed on its own |
|---|---|---|---|
| edited | day 9 | day 11 | yes |
| edited | day 10 | day 12 | no |
| edited | day 13 | day 13 | no |
| unedited | day 11 | none | no |

#### Scenario: The removals are saved together

- **WHEN** edited occurrences are removed on their own by a whole-series delete
- **THEN** none of them is saved before the removal of the earliest unedited occurrence and everything after it, and that one saves them all

##### Example: the order of the removals

| Edited occurrences before day 10 | Removals, in order |
|---|---|
| day 8, day 9 | day 8 alone, not saved; day 9 alone, not saved; day 10 and after, saved |
| none | day 10 and after, saved |

#### Scenario: A removal fails

- **WHEN** one of the removals fails
- **THEN** the delete fails with that error, and nothing of it stays pending for a later call to save

##### Example: which removal fails

| Edited occurrences before day 10 | Fails | Before the failure | The store is reset |
|---|---|---|---|
| day 8, day 9 | day 9 | day 8 alone, not saved | yes |
| day 9 | day 10 | day 9 alone, not saved | yes |
| none | day 10 | nothing | no |
