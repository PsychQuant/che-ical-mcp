# listed-event-end Specification

## Purpose

What the end of a timed event is when EventKit lists it over a change to summer time, for the tools that list events and for the checks and records of undo.

## Requirements

### Requirement: A listed event over a change to summer time has its stored end

When EventKit lists a timed event that has no recurrence rules, and the event's zone (the process zone when it has none) moves the clock forward after the event's start, at most 27 hours before its listed end and no later than the skipped time, a day at most, after that end, the server SHALL look the event up by its identifier. It SHALL use the event found when that one is in the same calendar and has the same start and an end later than the listed one by exactly the skipped time, and the listed event otherwise. When the lookup fails or finds nothing, a tool that reads events and a series delete SHALL use the listed event, and the undo of a creation SHALL be refused. This SHALL hold for the tools that read events over a date range, for the edited occurrences a series delete records for undo, and for the edited occurrences that the undo of a creation compares with the series. Which events a range finds SHALL stay EventKit's answer.

#### Scenario: An event can be affected

- **WHEN** an event is listed
- **THEN** it is looked up only when it is timed, has no recurrence rules, and its zone skips time after its start, from 27 hours before its listed end to the skipped time, a day at most, after it

##### Example: which listed events are looked up

In America/Los_Angeles the clock goes from 02:00 to 03:00 on 2027-03-14.

| Listed event | Looked up |
|---|---|
| 03-13 22:00 to 03-14 04:00 | yes |
| 03-14 00:00 to 03-14 01:30 | yes |
| 03-14 00:00 to 03-14 00:30 | no |
| 03-14 03:00 to 03-14 10:00 | no |
| 11-06 22:00 to 11-07 05:00 (the clock goes back) | no |
| 2026-10-31 22:00 to 2027-03-14 04:00 (the clock goes back, then forward) | yes |
| 03-13 22:00 to 03-15 06:00 (27 hours after the change) | yes |
| 03-13 22:00 to 03-15 06:01 | no |
| 03-13 22:00 to 03-14 04:00, all-day | no |
| 03-13 22:00 to 03-14 04:00, with recurrence rules | no |

#### Scenario: The stored event decides

- **WHEN** a listed event is looked up
- **THEN** the stored one is used only when it starts at the same time and ends later by exactly the skipped time

##### Example: which of the two is used

The event is listed as 03-13 22:00 to 03-14 04:00, and one hour is skipped.

| Stored event | Used |
|---|---|
| 22:00 to 05:00 | the stored one |
| 22:00 to 04:00 | the listed one |
| 22:00 to 06:00 | the listed one |
| 21:00 to 05:00 | the listed one |
| none | the listed one |

#### Scenario: The lookup gives nothing

- **WHEN** the lookup fails, or finds no event
- **THEN** a tool that reads events and a series delete use the listed event, and the undo of a creation is refused

##### Example: what is used when the lookup gives nothing

| Lookup | Reads and series delete | Undo of a creation |
|---|---|---|
| fails | the listed event | refused |
| finds nothing | the listed event | refused |
