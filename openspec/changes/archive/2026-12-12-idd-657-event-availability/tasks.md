## 1. Writes

- [x] 1.1 `availability` on create_event, create_events_batch and update_event; other values refused
- [x] 1.2 Written only where the calendar supports it; the response reports the value read after the save and notes a difference

## 2. Reads

- [x] 2.1 `availability` in event reads (standard, full, `fields`), left out when the calendar keeps none

## 3. Tests and texts

- [x] 3.1 Pure, handler and wiring tests
- [x] 3.2 Device measurement on iCloud
- [x] 3.3 README, skill, changelogs, release-gate section
