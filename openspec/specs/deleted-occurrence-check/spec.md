# deleted-occurrence-check Specification

## Purpose

How the deleted-occurrence check (#503) bounds the expansion of a series rule before it compares expected slots with listed ones.

## Requirements

### Requirement: Expansion cap of the deleted-occurrence check

The deleted-occurrence check SHALL expand a series' rule from its first slot to the end of the listing taking at most 20,000 slots. When a 20,001st slot of the rule is inside the expanded range, the expansion SHALL answer too many and the check SHALL answer unknown (more occurrences than the check expands), whether the rule is open, ends at a date, or is counted; for a counted rule this SHALL hold also when the 20,001st slot is its last (#576). A rule with 20,000 slots or fewer in range SHALL expand to all of them.

#### Scenario: A count of 20,001 is capped like an open rule

- **GIVEN** a daily rule counted at 20,001 occurrences, and a range past all of them
- **WHEN** the check expands it
- **THEN** the expansion answers too many, as it does for an open daily rule and for a count of 20,002 over the same range

#### Scenario: A count at the cap expands

- **GIVEN** a daily rule counted at 20,000 (or 19,999) occurrences, and a range past all of them
- **WHEN** the check expands it
- **THEN** the expansion returns all 20,000 (or 19,999) slots

#### Scenario: The verdict refuses past the cap

- **GIVEN** a daily rule counted at 20,001 occurrences, every slot listed and none edited, the listing covering the whole series
- **WHEN** the check decides
- **THEN** it answers unknown because the rule gives more occurrences than the check expands

<!-- @trace
source: idd-576-count-cap
updated: 2026-11-24
code:
  - Tests/CheICalMCPTests/DeletedOccurrenceHorizonTests.swift
  - CHANGELOG.md
  - Sources/CheICalMCP/EventKit/DeletedOccurrenceCheck.swift
-->

---
### Requirement: The off-rule refusal names an edited occurrence whose recurrence ID reads two ways

The deleted-occurrence check SHALL decide every write as before this change: a listed occurrence whose slot falls where the rule gives none SHALL still make the check unable to tell, and the write SHALL be refused. When every such slot is the instant reading of an occurrence edited on its own of a timed series with no time zone, whose `/RID=` digits read as wall-clock time in this Mac's zone give another instant (`UndoPostState.wallClockReading`), the refusal SHALL name that cause (`editedSlotTwoReadings`): the occurrence's original time is an instant or the slot's wall-clock time written as UTC, which cannot be told apart, and read as an instant it falls where the rule gives none (#539, #553). Otherwise the refusal SHALL keep the cause "a listed occurrence falls where the rule gives none".

#### Scenario: A floating series with an occurrence edited while it was floating

- **WHEN** a weekly series at 20:00 with no time zone, on a Mac at Asia/Taipei, has an occurrence edited while it had no zone, so its `/RID=` digits are 20:00 UTC of its day, and a whole-series zone write is checked
- **THEN** the write is refused, and the refusal names the two readings instead of the general off-rule cause

##### Example: the cause by host and listing

| Host | Listed off-rule slots | Cause |
|---|---|---|
| Asia/Taipei | the edited occurrences only | `editedSlotTwoReadings` |
| America/Los_Angeles, across 2027-03-14 | the edited occurrences only | `editedSlotTwoReadings` |
| UTC | none (the two readings are one instant) | no refusal from this branch, as before |
| Asia/Taipei | an edited occurrence and a stray Sunday | `listedOffRule` |

<!-- @trace
source: idd-553-two-readings-cause
updated: 2026-12-04
code:
  - Tests/CheICalMCPTests/LinearListingWiringTests.swift
  - Tests/CheICalMCPTests/DeletedOccurrenceHorizonWiringTests.swift
  - Tests/CheICalMCPTests/DeletedOccurrenceWiringTests.swift
-->