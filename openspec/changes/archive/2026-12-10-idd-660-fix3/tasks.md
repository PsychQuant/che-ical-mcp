## 1. The rule

- [x] 1.1 Remove condition 2: `refuseIfUndecidable` reads condition 1 and the start holder only; `mayBeStale` removed. Verify: `StaleSlotLimitsTests` and `StaleSlotRecreatedTests` red first for the round-3 shapes, round 2's limits, the repeated hour and the accepted cost; the common path with no series move written back; mutants (condition 1 dropped, the start holder dropped, an edited occurrence counted as plain) red.

## 2. The text

- [x] 2.1 The refusal drops the whole-days sentence, says the identifier may still record the original slot, tells an occurrence moved on its own and not carried by a later whole-series move from the stale case, and says to give a retried undo up once created by hand. Verify: `StaleSlotUndoHandlerTests` (host-zone offsets computed on the host).

## 3. Texts on every surface

- [x] 3.1 The four descriptions, the manifest, both READMEs, the CHANGELOG, the release gate, `ArchivedChangesDocsTests`' list and header. Verify: `StaleSlotDocsTests` (red before the texts), `ManifestParityTests`, `ArchivedChangesDocsTests`.
