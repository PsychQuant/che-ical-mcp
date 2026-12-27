# whole-series-delete Specification

## Purpose

How `delete_event` and `delete_events_batch` with span `all` remove a recurring series whose first occurrence was deleted, so that no occurrence edited on its own is left behind.

## Requirements

### Requirement: A whole-series delete removes the edited occurrences on their own

When `delete_event` with span `all`, or a row of `delete_events_batch` with span `all`, deletes a recurring series from its earliest unedited occurrence because the series' first occurrence was deleted, it SHALL remove each listed occurrence of the series that was edited on its own, and the earliest unedited occurrence with everything after it, in one save. When one of the removals fails, the server SHALL drop the removals of this delete that are not saved yet, and the delete SHALL fail with that error. When the series can no longer be found or listed at this point, the delete SHALL remove nothing and fail.

#### Scenario: The series was moved after an occurrence was edited

- **GIVEN** an occurrence edited on its own, whose identifier still names its day from before the whole series was moved
- **WHEN** the whole series is deleted from its earliest unedited occurrence
- **THEN** the edited occurrence is removed on its own, whatever day it starts on and whatever day its identifier names

##### Example: every edited occurrence is removed on its own

The earliest unedited occurrence starts on day 10.

| Occurrence | Starts on | Day in its identifier | Removed on its own |
|---|---|---|---|
| edited | day 9 | day 11 | yes |
| edited | day 10 | day 12 | yes |
| edited | day 13 | day 13 | yes |
| unedited | day 11 | none | no |

#### Scenario: The removals are saved together

- **WHEN** edited occurrences are removed on their own by a whole-series delete
- **THEN** none of them is saved before the removal of the earliest unedited occurrence and everything after it, and that one saves them all

##### Example: the order of the removals

| Edited occurrences | Removals, in order |
|---|---|
| day 9, day 13 | day 9 alone, not saved; day 13 alone, not saved; day 10 and after, saved |
| none | day 10 and after, saved |

#### Scenario: A removal fails

- **WHEN** one of the removals fails
- **THEN** the delete fails with that error, and nothing of it stays pending for a later call to save

##### Example: which removal fails

| Edited occurrences | Fails | Before the failure | The store is reset |
|---|---|---|---|
| day 9, day 13 | day 13 | day 9 alone, not saved | yes |
| day 9 | day 10 | day 9 alone, not saved | yes |
| none | day 10 | nothing | no |

#### Scenario: The series cannot be found again

- **WHEN** the series is no longer found or listed when its edited occurrences are looked for
- **THEN** the delete removes nothing and fails

No executable check: the lookup needs EventKit; the order of the code is pinned by a source test.
