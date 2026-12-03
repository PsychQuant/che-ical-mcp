## ADDED Requirements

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
