## 1. The text

- [x] 1.1 The refusal says only what the server knows and the discard-first order, for both kinds. Verify: `StaleSlotUndoHandlerTests` (red before), the withdrawn advice checked absent.

## 2. The accepted cost and the batch case

- [x] 2.1 A test for the second accepted-cost shape; a test for the ordinary batch order; two tests of `main` assert the refusal's text and that nothing was written. Verify: `StaleSlotLimitsTests`, `UndoBatchRestoreTests`, `SeriesExceptionsUndoTests`.

## 3. Texts on every surface

- [x] 3.1 The descriptions, both READMEs, the CHANGELOG, the release gate, `ArchivedChangesDocsTests`' lists. Verify: `StaleSlotDocsTests` (red before the texts), `ManifestParityTests`, `ArchivedChangesDocsTests`.
