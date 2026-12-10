> Note (2026-12-10, #560): what this change's text says #673 would or would not lift is withdrawn by the maintainer's decision after verify round 11 (「刪掉預測，再驗一輪」); idd-560-drop-673-forecast replaces it with the limits' cause and a pointer to #673. The text below is not rewritten.

## Problem

PsychQuant/che-ical-mcp#560 verify round 10 (its report is under the coordinator's verify directory; the findings are summarised here). The write-back's answer qualified its count with directions: the fixed sentence said the count "can be one too low", and the hedge named two cases. Known limit (a) also makes the count one too high for a record at a later plain occurrence's slot (#659) and for an occurrence the capture left out (#665), so the answer's stated conditions could point the reader the wrong way. The documents also said #673 would lift every limit, while the note on #673 said it would not lift two of them. They contradicted each other.

The maintainer answered 「簡化後再修一輪」: simplify, with no change of behaviour.

## Root Cause

The record holds each edited occurrence's start, not the slot it left. The count's error has terms in both directions that the record cannot show, so any list of cases in the answer is incomplete.

## Proposed Solution

No change to what the undo writes or refuses:
- **The answer names no direction and lists no cases.** The fixed sentence says the count is worked out from the record and can be off by one or more, and that the series' own occurrence can come back beside the written-back one where the slot it left is outside the window. The hedge, shown when the record holds other edited occurrences, says the count can be off by one for each of them, in either direction. Its subject names which series in a batch.
- **The scope of #673, from the code.** Recording each occurrence's own slot would let the capture and the undo judge each listed occurrence by the slot it left. That lifts (c) and every term of (a) about a listed occurrence, #659's and #665's stale `/RID=` included (the capture judges a listed edited occurrence by its recorded slot today). For (b) the undo would know where the extra occurrence is, but removing it takes a write outside the windows, which the restore does not make. It would not lift the term for an occurrence moved more than a year outside the windows, which the capture never lists.
- **Limit (a).** Its causes are marked as examples. The shared-slot term counts only a slot no plain occurrence holds, which is how the code counts it. The sentence "where nothing falls under (a) the calendar comes back as it was" is dropped from the documents.
- **The Scenario.** It states the calendar slot by slot.

## Non-Goals

- New decision logic or refusals; round 8's row 15; round 9's row 9.

## Success Criteria

- Every Example has a test that carries its marker; the hedge's mutants turn tests red.
- `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/DeleteUndo.swift (the answer), Sources/CheICalMCP/EventKit/SeriesExceptions.swift and CollisionYield.swift (comments), Sources/CheICalMCP/Server.swift (descriptions). Affected texts: mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md. Affected tests: SeriesExceptionsRestorerTests, ZonedSeriesUndoOnMainTests, CollisionRefusalHandlerTests, UndoForecastDocsTests, ManifestParityTests, ArchivedChangesDocsTests.
