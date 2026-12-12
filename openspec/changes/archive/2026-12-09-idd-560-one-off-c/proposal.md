> Note (2026-12-10, #560): what this change's text says #673 would or would not lift is withdrawn by the maintainer's decision after verify round 11 (「刪掉預測，再驗一輪」); idd-560-drop-673-forecast replaces it with the limits' cause and a pointer to #673. The text below is not rewritten.

## Problem

PsychQuant/che-ical-mcp#560 verify round 8 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7540144376). Three documents are out of step with the code:
- The Scenario "A plain and an edited occurrence recorded at the first slot" promises the write-back, and the calendar as before the delete, for records the code refuses.
- The bundle manifest leaves out the two premise refusals.
- The documents do not state three known limits of the premise checks.

The maintainer decided on 2026-12-09 (「照你的建議作」) to stop chasing shapes and do one last small round of documents only.

## Root Cause

The record holds each edited occurrence's start, not the slot it left. The start checks therefore cannot catch every shape, and the documents claimed more than the checks give.

## Proposed Solution

No change to what the undo does:
- The Scenario's WHEN carries the premise conditions and exclusions; its THEN makes "the calendar as before" conditional.
- Three known limits are stated, each naming #673 as the way out (record each occurrence's own slot at the delete once that read is measured): (a) a second stale record that names the edited occurrence's own slot while its own slot lies past the window; (b) an edit across a window edge; (c) two refused shapes in which a write-back would have been right.
- A test records (a) as current behaviour.
- The two Examples that described code no longer present lose that part of their THEN.

## Non-Goals

- New decision logic or refusals; #659, #660, #662, #665.

## Success Criteria

- Every Example has a test that carries its marker.
- `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: none that changes behaviour. Affected texts: mcpb/manifest.json, Sources/CheICalMCP/Server.swift (descriptions), Sources/CheICalMCP/EventKit/CollisionYield.swift (reasons and comments), README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md. Affected tests: ZonedSeriesUndoOnMainTests, CollisionYieldTests, ManifestParityTests, UndoForecastDocsTests.
