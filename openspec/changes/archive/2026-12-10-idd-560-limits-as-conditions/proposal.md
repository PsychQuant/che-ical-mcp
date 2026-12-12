> Note (2026-12-10, #560): what this change's text says #673 would or would not lift is withdrawn by the maintainer's decision after verify round 11 (「刪掉預測，再驗一輪」); idd-560-drop-673-forecast replaces it with the limits' cause and a pointer to #673. The text below is not rewritten.

> Note (2026-12-10, #560): this change is superseded by idd-560-answer-off-by-one, which modifies the same requirement again: the answer names no direction, limit (a)'s causes are examples, the shared-slot term counts a slot no plain occurrence holds, and #673's scope is stated from the code. The text below is not rewritten.

## Problem

PsychQuant/che-ical-mcp#560 verify round 9 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7574075322). The known limits of the write-back were stated as lists of shapes, and each round found a shape a list had missed:
- a stale record that names a slot deleted on its own, its own slot past the window, makes the count one too low, and no surface stated it;
- the undo's own answer stated that count, and the slot the occurrence left, as fact where they can be wrong;
- the list of refusals where a write-back would have been right missed at least three shapes.

The maintainer decided on 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7575191620) to state the limits as conditions, hedge the answer, and take the remaining LOW rows, with no change of behaviour.

## Root Cause

The record holds each edited occurrence's start and recorded slot, not its own slot. The restore counts the slots the record leaves unaccounted for, less one, which is the count of occurrences deleted on their own only when every recorded occurrence's own slot is a slot of the recreated series inside the windows.

## Proposed Solution

No change to what the undo writes or refuses:
- The known limits are stated as conditions on the record, read from `SeriesExceptionsRestorer.restore`: (a) the count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the windows, and one too high for each recorded at a later plain slot (#659), left out with its own slot inside (#665), or recorded at a slot another record already names; (b) such an occurrence whose own slot the series has outside the windows comes back beside a plain occurrence there; (c) the premise checks refuse where (a) and (b) would leave the calendar as it was, for a start outside the windows or, through a stand-in, off an unaccounted slot.
- The undo's answer says what the count left out and when that is one too low for the written-back occurrence, and, when the record holds other edited occurrences, adds a hedge instead of stating the count as fact (an `Outcome` field, single and batch).
- The two premise refusals go through the tool, batch, listing and advance-note tests; the no-collision listing is compared in full; the refusal type's initializer is `fileprivate`.

## Non-Goals

- New decision logic or refusals; #659, #660, #662, #665, #673.

## Success Criteria

- Every Example has a test that carries its marker; the hedge's mutants turn tests red both ways.
- `spectra validate` passes and `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/SeriesExceptions.swift (an `Outcome` field), Sources/CheICalMCP/EventKit/DeleteUndo.swift (the answer's sentence and hedge), Sources/CheICalMCP/EventKit/UndoEventOutcome.swift (the batch answer), Sources/CheICalMCP/EventKit/CollisionYield.swift (comments; a `fileprivate` initializer), Sources/CheICalMCP/Server.swift (descriptions). Affected texts: mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md. Affected tests: SeriesExceptionsRestorerTests, ZonedSeriesUndoOnMainTests, CollisionChainUndoTests, CollisionRefusalHandlerTests, CollisionYieldTests, UndoForecastDocsTests, ManifestParityTests.
