## Problem

PsychQuant/che-ical-mcp#560 verify round 11 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7580894470). The documents of #560 said what #673 (recording each occurrence's own slot at the delete) would and would not lift. Each round found that forecast wrong in some part: round 11 found that its claim about limit (b) rests on an unstated design choice. The maintainer decided to remove the forecast and verify once more (「刪掉預測，再驗一輪」).

## Root Cause

What a change not yet designed would do cannot be stated as a consequence of the code.

## Proposed Solution

No change to what the undo writes, refuses or records:
- Every surface gives one statement of cause and one pointer, nothing about outcome: "These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673."
- Limit (a) says #665's occurrence was left out of the record, not that it was not listed. "Never listed" is kept only for an occurrence moved more than a year outside the windows.
- The answer:
  - It says limit (b) for the written-back occurrence where it applies: the plain occurrence comes back at the slot that occurrence left, apart from the one-off at its start.
  - The hedge says any of the other edited occurrences can come back beside a plain occurrence, not one of them.
  - In a batch, the count is said to come from the records of the series.

## Non-Goals

- New decision logic or refusals; round 8's row 15; round 9's row 9.

## Success Criteria

- No surface forecasts what #673 would or would not lift; negative pins per document fail when a forecast sentence is restored.
- Every Example has a test that carries its marker.

## Impact

- Affected specs: undo-history-discard (MODIFIED: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/DeleteUndo.swift and UndoEventOutcome.swift (the answer's wording), Sources/CheICalMCP/EventKit/CollisionYield.swift and SeriesExceptions.swift (comments), Sources/CheICalMCP/Server.swift (descriptions). Affected texts: mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md. Affected tests: SeriesExceptionsRestorerTests, UndoBatchRestoreTests, ZonedSeriesUndoOnMainTests, UndoForecastDocsTests, ManifestParityTests, ArchivedChangesDocsTests.
