# device-check-calendars Specification

## Purpose

Which calendars and reminder lists a release-gate run may write into and delete, and how its closing count is read (#687).

## Requirements

### Requirement: A device check writes into and deletes only the calendars it created

The release-gate rules file SHALL state once, before its first release-gate section, one rule for the throwaway calendars and reminder lists of every release gate, which takes precedence over a section's own sentences.

A name SHALL hold the section's issue number and a suffix used only once, also after a rename; Before it creates one, a run SHALL look on this Mac that no calendar and no list has the name, whatever its letter case, and take another suffix when one has. Only three steps, which the rule lists by section number, are free of both: they test one name used twice and use the same name.

A calendar or list is the run's own only when `create_calendar` answered `created`; the run SHALL note its identifier, its name and a later name. After any other answer, or none, the run SHALL neither write into, delete nor use the identifier of what the answer names, SHALL note the name, and SHALL stop that step; a new try starts over with another suffix. The one step that tests an answer of `skipped` (#273) goes on with its reading of the undo history when it gets it. Where a section says that the user makes one by hand, the user says which one it is, the run notes its identifier and MAY write into it where the section says so, and only the user deletes it.

A run SHALL delete only its own, by the identifiers it noted, once each and with what they hold, also what someone else put into one meanwhile (accepted: its name is used once), whether it ended, stopped or failed; a deletion that fails or gets no answer is not repeated. No section SHALL have deletion steps of its own beside this. The closing count SHALL be taken twice, the first at least one minute after the last deletion, or after the last creation when nothing was deleted, and the second at least one minute after the first; a count that fails or gets no answer is taken once more, and when that gives no list either the check does not pass and the maintainer is told; a further count that a section asks for is sorted the same way; it SHALL cover calendars and lists, SHALL be filtered on this Mac to those with a noted identifier or the section's issue number in the name, and SHALL neither write nor delete. Each one found SHALL be sorted into the first that fits of a closed list of three: (a) an identifier that was noted: it is still there; (b) another identifier under a name that was noted: it came back or someone else made it, which the name does not tell; (c) any other, without effect on the check. With one in (a) or (b) the check does not pass and the maintainer is told; with a list from both counts and none in either it passes.

Public text SHALL give only numbers and classes, and what the section itself says may be written: titles of throwaway events, truth values and the shape of an identifier. The section on the undo after a series got another identifier (#537) SHALL put into the issue, for each shape, its title and result, whether step 4 answered that the slot was restored already, `id_changed` of steps 3, 5 and 6, whether the answer that moved it back in steps 3 and 6 named a new ID, and for a refusal the step, the shape and the check that refused; its run on a stale reading SHALL put there the title, left out when the series was not made, and either the result or the step it stopped at.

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
- **THEN** from its clean-up to its end it is word for word the passage the test holds: it deletes by the rule and has no deletion step of its own, says what to do when the series was not read in either calendar after the user moved it, and that the user deletes one only when it is known to be this run's, and lists what is put into the issue

##### Example: two calendars of one name

- **GIVEN** the sections of the same file on `find_duplicate_events` (#437), on a batch undo (#287) and on calendar operations (#273)
- **WHEN** they are read
- **THEN** the first creates the server's calendar, has the user make one of the same name in another source, and writes into each by `calendar_id`; the other two hold the steps the rule names as exceptions; each of the three steps is word for word the one the test holds

---
### Requirement: A retry row compares two readings of one range

In the release-gate sections on a retry with excluded dates (#544) and on a duplicate create (#578), each retry SHALL have a reading of the throwaway calendar before it and one after it, by the same call. The range SHALL be from 00:00 seven days before the earliest occurrence of the shape to 00:00 seven days after the latest occurrence of the series that was built and of the one the retry asks for; a retry without a recurrence rule asks for none. Row 14 of #544 has a range of its own, seven days on each side of its series.

In rows 1 to 13 of #544 and in #578 the two readings SHALL be equal. In row 14 a retry wrote something, and the release is not tagged, when its answer is `created`, or when the readings differ in the number of occurrences or in the title, start, end or identifier of one. When they differ in another field only, the calendar SHALL be read once more: equal to the reading before the retry, the name of the differing field is reported to #591 and the row goes on; still different, or when that reading fails or gets no answer, it counts as written. Public text on rows 13 and 14 SHALL give the shape of an identifier only, in the words that row lists; row 14 also gives the digits after `/RID=` and the start times, which are what it measures.

#### Scenario: The reading after a retry is not the one before it

- **WHEN** a retry is answered and the calendar is read again
- **THEN** the row says whether that is a write, a difference to note, or neither

##### Example: the range of a retry row and a difference between its readings

- **GIVEN** the two sections of `.claude/rules/mcp-binary-version-testing.md`
- **WHEN** they are read
- **THEN** the one on #544 has once, and the one on #578 has not, the sentences on the range of rows 1 to 13 and on that of row 14, on what row 14 counts as a write, on the second reading and on what is said of an identifier; the one on #578 has once the sentence that takes the same range and asks for equal readings
