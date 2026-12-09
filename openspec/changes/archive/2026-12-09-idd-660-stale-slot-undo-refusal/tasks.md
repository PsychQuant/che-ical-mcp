## 1. Behaviour

- [x] 1.1 `StaleSlotCheck` and `EventKitError.undoSlotUndecidable`; one call in each held branch of `SeriesExceptionsUndo` (`undoDeleteOccurrence` with the wrapper's `kind`, `recreateDeletedEvent`). Verify: `StaleSlotUndoTests` (#660 the own delete of a stale occurrence is refused; #660 an edited occurrence deleted as an event in the same shape is refused; #660 a stale record on a later slot is refused too; #660 shapes outside the three conditions keep the held answer; #660 a recreation under the same identifier is refused, writing nothing), red on `main` for the first two.
- [x] 1.2 Handler and batch: `StaleSlotUndoHandlerTests` (#660 the refusal reaches the caller and the entry is kept; #660 a split move's source in the same shape is refused; #660 a batch member in the same shape is refused after the members before it).

## 2. Texts

- [x] 2.1 `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG, the release-gate section. Verify: `StaleSlotDocsTests` (#660 the texts say the undo is refused where the check cannot decide).

## 3. Checks

- [x] 3.1 Mutants for each new branch; the held-answer test files; `ArchivedChangesDocsTests` lists this change; three full suites at the final head (host, `TZ=UTC`, `TZ=America/Los_Angeles`), one after another; removed-test check.
