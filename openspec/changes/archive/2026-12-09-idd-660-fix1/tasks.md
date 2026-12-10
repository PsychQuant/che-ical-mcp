## 1. Behaviour

- [x] 1.1 Reproduce verify round 1's Variant A (through both callers), the renamed holder, and the in-day move, red on the first change (`StaleSlotRecreatedTests`).
- [x] 1.2 `StaleSlotCheck`: the day grid in the record's zone and a plain occurrence of the series under any of its names at the start; `undoSlotUndecidable` carries the start and zone; the text names the start, says to look before creating, and the split-move text says only what is known. Verify: `StaleSlotRecreatedTests`, `StaleSlotUndoTests` (the control that pinned the false answer replaced), `StaleSlotUndoHandlerTests`.
- [x] 1.3 `UndoOperation.beforeWriteCause`: the batch text names why a refused member wrote nothing. Verify: `StaleSlotUndoHandlerTests` (hostile title through the production builders, three-member batch).

## 2. Texts

- [x] 2.1 Descriptions (`undo`, `delete_event`, `move_events_batch`), the manifest's `undo` summary, both READMEs, the CHANGELOG, the release gate; a dated note on the first change's proposal. Verify: `StaleSlotDocsTests`, `ManifestParityTests`.

## 3. Checks

- [ ] 3.1 Mutants for each new branch; the held-answer test files; `ArchivedChangesDocsTests` lists this change; three full suites at the final head (host, `TZ=UTC`, `TZ=America/Los_Angeles`), one after another; removed-test check.

> **Note (2026-12-10, verify round 2 of #660):** task 3.1 is left open above because the archive commit came before it ran; it was run at `9c7ade22`, after this change was archived (mutants, the held-answer files, three full suites, the removed-test check), as the fix round's Implementation Complete on #660 reports.
