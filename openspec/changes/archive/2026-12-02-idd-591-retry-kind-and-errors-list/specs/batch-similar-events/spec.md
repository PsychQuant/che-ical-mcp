## ADDED Requirements

### Requirement: A failed similar-events search is reported per title and calendar

When a similar-events search of `create_events_batch` fails, the response SHALL carry `similar_events_errors` as a list with one entry for each failed search, each an object with `title` (the row's title searched), `calendar` (the identifier of the calendar searched) and `error` (the sanitized error text). Two failed searches of the same title in two calendars SHALL be two entries; no failure SHALL replace another. Without a failed search the field SHALL be absent. A failed search SHALL NOT change any row's result. This replaces the object keyed by title (#592), where a title searched in two calendars kept one error: a client that read the field as an object must read it as a list (#591).

#### Scenario: The same title fails in two calendars

- **WHEN** a batch writes "Standup" in calendar A and "Standup" in calendar B, and both searches fail
- **THEN** both rows succeed, and `similar_events_errors` lists two entries, one with `title` "Standup" and A's identifier, one with `title` "Standup" and B's

##### Example: errors kept

| Searches | Failed | `similar_events_errors` |
|---|---|---|
| "Standup" in A, "Standup" in B | both | two entries, A and B |
| "Standup" in A, "Retro" in A | "Retro" | one entry, "Retro" in A |
| "Standup" in A | none | absent |
