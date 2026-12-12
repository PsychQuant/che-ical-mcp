## 1. Decision and restore

- [x] 1.1 `CollisionYield.decide` (yield / refuse / none) from the record, with `main`'s first check against the rule's slots, the candidates excluding kept slots and other edited starts, and the stand-in refusals; tests `CollisionYieldTests` (Example "#560 the colliding occurrence's slot cannot be identified", "#560 a count read through a stand-in refuses", "#560 an edit before the start read through a stand-in refuses")
- [x] 1.2 The restorer yields only the colliding record and refuses after the write where the decided slot does not hold; tests `SeriesExceptionsRestorerTests` (Example "#560 restorer yields only the colliding record", "#285 a colliding record without an identified slot is deleted again", "#560 genuinely edited first occurrence")
- [x] 1.3 The decision before `store.makeEvent()` in `recreateDeletedEvent`, and the batch pre-check in `verifyHistoryTarget`; source pins `SeriesDeleteForecastWiringTests`
- [x] 1.4 Store level in three zones: `ZonedSeriesUndoOnMainTests` (Example "#560 moved one period later", "#560 edited occurrence moved before the first slot", "#560 later move read through a stand-in", "#560 record with other exceptions", "#560 an edit before the start read through a stand-in refuses", "#560 a count read through a stand-in refuses") and the chain `CollisionChainUndoTests` (Example "#560 the colliding edited occurrence restored and its own delete undone"), red before the change
- [x] 1.5 The refused shapes through the `undo` tool and the history: `CollisionRefusalHandlerTests` (Example "#560 a refused undo keeps its entry and discard_id removes it")

## 2. Advance note

- [x] 2.1 The forecast decided by the same call, single, batch and dry run, agreeing with the undo's answer: `SeriesDeleteForecastTests` (Example "the delete forecasts the colliding record yielding", "a delete through a stand-in forecasts what the undo does with the collision", "the delete forecasts a refused undo", "the dry run forecasts the colliding record yielding", "no collision forecast for an edited first occurrence or a later slot")
- [x] 2.2 The notes on every surface: `SeriesDeleteForecastHandlerTests` (Example "the collision note has no count")

## 3. Matrix

- [x] 3.1 `FloatingSeriesUndoMatrixTests`: every cell without a collision as `main`; yield cells differ from `main` only by the yielded slot; refused cells write nothing; cells pinned label by label with their decision

## 4. Texts and gate

- [x] 4.1 Server.swift descriptions, mcpb/manifest.json (ManifestParityTests), README.md, README_zh-TW.md, CHANGELOG.md, pins in UndoForecastDocsTests
- [x] 4.2 Release gate section for #560 rewritten (not run)

## 5. Verification

- [x] 5.1 Mutants for each new branch and clause
- [x] 5.2 Full suite in three zones (host, TZ=UTC, TZ=America/Los_Angeles): run at 25755f62 after this archive, recorded in the Implementation Complete of 2026-12-07 (ticked by idd-560-yield-c, verify r6 finding 30)
