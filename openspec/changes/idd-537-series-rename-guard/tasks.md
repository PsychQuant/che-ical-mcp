## 1. The name table

- [x] 1.1 `SeriesRecreations.noteRename(from:to:externalIdentifier:)`: a link from the old name to the new one, without `/RID=`; nothing for an identifier `identifierChanged` does not count. Verify: `SeriesRenameTests`; markers `spec-example: undo-history-discard / A rename is noted as a name of the same series`, `… / No name is noted for an unchanged identifier`, `… / An occurrence known by its external identifier only holds the slot`, `… / A recreated series renamed by a move holds the slot`.

## 2. The five writes

- [x] 2.1 `EventKitManager.noteSeriesRename` and its five calls, before each `.sameEvent` rewrite. Verify: `SeriesRenameWiringTests`; marker `spec-example: undo-history-discard / The renaming writes note the name before they move the records`.

## 3. Texts

- [x] 3.1 Both READMEs and `CHANGELOG.md` (`SeriesRenameDocsTests`); a #537 release-gate section, not blocking a tag.

## 4. Checks

- [x] 4.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name).
- [x] 4.2 Mutants, one per new branch, site and text, each seen red.
