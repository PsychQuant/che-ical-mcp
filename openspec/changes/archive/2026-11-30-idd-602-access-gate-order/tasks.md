## 1. Test

- [x] 1.1 `AccessGateOrderDispatchTests`: every declared tool on the listed argument cases (both entities refused under three statuses; only the entity each call reads refused, both directions for entries reading both); fixtures of every `UndoOperation` case (`RecordKind`, mapped by a switch the compiler checks) through undo, `keep_later_edits`, `restore_available`, redo and the `undo` and `redo` tools, with both entities refused and, for one-entity fixtures, only their own refused; the delete-undo store double; source pins for `delete_reminder` (handler and manager) and for the dispatch to production's `EventKitSeriesExceptionsStore`; a case for every declared tool. Not covered: mixed-entity undo batches with one entity refused; redo through the `redo` tool beyond the three completion fixtures; production's store at run time; state kept between calls. Verify: green on `main`; one mutant per path kind goes red, and each removed or swapped gate goes red.

## 2. Checks

- [x] 2.1 Suite in three zones, removed-test check, CI.
