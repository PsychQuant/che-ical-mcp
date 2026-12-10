## 1. Pins and wording

- [x] 1.1 Pins on each surface for the accepted-cost property and the batch property's opening and deciding halves and what discard_id gives up; each newly pinned phrase deleted in turn turns the docs test red (25 deletions). Verify: `StaleSlotDocsTests`.
- [x] 1.2 The split-move tests assert no instruction about the copy; a mutant appending "Keep it." turns them red. Verify: `StaleSlotUndoHandlerTests`.
- [x] 1.3 The batch property on every surface without a presupposed series member and with the held answer; the attribution; the stale docs-table entry. Verify: `StaleSlotDocsTests`, `ManifestParityTests`, `ArchivedChangesDocsTests`.
