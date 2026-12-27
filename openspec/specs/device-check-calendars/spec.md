# device-check-calendars Specification

## Purpose

Which calendars and reminder lists a release-gate run may write into and delete, and how its closing count is read (#687).

## Requirements

### Requirement: A device check writes into and deletes only the calendars it created

The release-gate rules file SHALL state once, before its first release-gate section, one rule for the throwaway calendars and reminder lists of every release gate, which takes precedence over a section's own sentences.

A name SHALL hold the section's issue number and a suffix used only once, also after a rename; the only steps free of this are the three the rule lists by section number, because they test one name used twice. Before it creates one, a run SHALL look on this Mac that no calendar and no list has the name, whatever its letter case.

A calendar or list is the run's own only when `create_calendar` answered `created`; the run SHALL note its identifier, its name and a later name. After any other answer, or none, the run SHALL neither write into, delete nor use the identifier of what the answer names, SHALL note the name, and SHALL stop that step; a new try starts over with another suffix. Where a section says that the user makes one by hand, the user says which one it is, the run notes its identifier and MAY write into it where the section says so, and only the user deletes it.

A run SHALL delete only its own, by the identifiers it noted, once each, whether it ended, stopped or failed; where a section has clean-up steps of its own, those steps and their flags are that deletion. The closing count SHALL cover calendars and lists, SHALL be filtered on this Mac to those with a noted identifier or the section's issue number in the name, and SHALL neither write nor delete. Each one found SHALL be sorted into the first that fits of a closed list of three: (a) an identifier that was noted: it is still there; (b) another identifier under a name that was noted: it came back or someone else made it, which the name does not tell; (c) any other, without effect on the check. With one in (a) or (b) the check does not pass and the maintainer is told; with none in either count it passes.

Public text SHALL give only numbers and classes, and what the section itself says may be written: titles of throwaway events, truth values and the shape of an identifier. A section that has clean-up steps of its own SHALL say what to do for every outcome of the step before, no answer and nothing created included, and SHALL delete nothing the run did not create.

#### Scenario: A run finds a calendar of its name, or one is left at the end

- **WHEN** a release-gate run creates throwaway calendars, or counts at the end what is left
- **THEN** it writes into its own and into those the user made for it, deletes only its own, and each one left has one written outcome

##### Example: the rule stands once, before the gates

- **GIVEN** `.claude/rules/mcp-binary-version-testing.md`
- **WHEN** it is read
- **THEN** the section of the rule is there exactly once, before the first release gate, and is word for word the one the test holds

##### Example: what the closing count finds

- **GIVEN** the same section
- **WHEN** it is read
- **THEN** its closing count gives the classes (a), (b) and (c) in this order and no other, says of each whether the check passes, and neither writes nor deletes

##### Example: the clean-up of the stale-read run

- **GIVEN** the section of the same file on the undo after a series got another identifier (#537)
- **WHEN** it is read
- **THEN** its clean-up is word for word the one the test holds: it reads and deletes only the calendars answered `created`, by the identifier of that answer, and has an outcome for a calendar that is not found, one that cannot be read, a run without the series, a deletion that fails or gets no answer, and a series moved into another calendar

##### Example: two calendars of one name

- **GIVEN** the sections of the same file on `find_duplicate_events` (#437), on a batch undo (#287) and on calendar operations (#273)
- **WHEN** they are read
- **THEN** the first creates the server's calendar, has the user make one of the same name in another source, and writes into each by `calendar_id`; the other two hold the steps the rule names as exceptions

---
### Requirement: A retry row compares two readings of one range

In the release-gate sections on a retry with excluded dates (#544) and on a duplicate create (#578), each retry SHALL have a reading of the throwaway calendar before it and one after it, by the same call. The range SHALL be from 00:00 seven days before the earliest occurrence of the shape to 00:00 seven days after the latest occurrence of the series that was built and of the one the retry asks for; a retry without a recurrence rule asks for none. Row 14 of #544 has a range of its own, seven days on each side of its series.

In rows 1 to 13 of #544 and in #578 the two readings SHALL be equal. In row 14 a retry wrote something, and the release is not tagged, when its answer is `created`, or when the readings differ in the number of occurrences or in the title, start, end or identifier of one. When they differ in another field only, the calendar SHALL be read once more: equal to the reading before the retry, the difference is noted and the row goes on; still different, it counts as written. Public text on rows 13 and 14 SHALL give the shape of an identifier only, in the words that row lists.

#### Scenario: The reading after a retry is not the one before it

- **WHEN** a retry is answered and the calendar is read again
- **THEN** the row says whether that is a write, a difference to note, or neither

##### Example: the range of a retry row and a difference between its readings

- **GIVEN** the two sections of `.claude/rules/mcp-binary-version-testing.md`
- **WHEN** they are read
- **THEN** each has the sentences on the range, on what row 14 counts as a write, on the second reading and on the shapes of an identifier, once
