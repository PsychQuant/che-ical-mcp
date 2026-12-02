<!--
No [P]: every task ends in a build or a test run, and this machine runs one build at a time (the shared build lock).
-->

## 1. Decision (pure, `CreateRetryMovedFirst.swift`)

- [x] 1.1 `secondSlot(of:start:zone:)`, `movedFirstOccurrence(candidates:isAllDay:request:series:firstSlot:)`, `movedReason(seriesID:)`, `EditedOccurrenceAddress.echoedSeries` and the `createRetryMovedFirstOccurrence` error. Verify: `CreateRetryMovedFirstOccurrenceTests`, red against stubs that return `main`'s answer.

## 2. Wiring (`EventKitManager.createEvent`)

- [x] 2.1 The moved read after both reads missed, for a recurring request only, before any write; `movedSeriesRead` and `movedFirstSlot`. Verify: `CreateRetryMovedFirstOccurrenceWiringTests`, `CreateRetryMovedFirstOccurrenceHandlerTests`.

## 3. Texts

- [x] 3.1 CHANGELOG `[Unreleased]`, both READMEs, the gate section (not measured on a device). Verify: content review.

## 4. Proof

- [x] 4.1 Three-zone suite, removed-test check, mutants.
