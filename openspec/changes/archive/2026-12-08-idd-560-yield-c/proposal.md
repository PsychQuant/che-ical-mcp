## Problem

PsychQuant/che-ical-mcp#560, verify round 6 of the colliding-exception strategy (`idd-560-colliding-exception-yields`, `idd-560-yield-b`). Two batch defects and four disagreements between the code, the spec and the tests:

- A batch holding a record whose undo the collision refuses was checked after the restore destinations and after `restore_available` split it, so `restore_available` could write the batch's other members.
- The batch delete's advance notes still forecast a restore for the other rows of such a batch, and no note said the call's undo would be refused.
- The yield took the candidate the edited occurrence starts at when two or more were left, though the record cannot tell that slot from one deleted on its own; another edited occurrence's recorded slot counted as a candidate.
- The spec put `main`'s path for an off-rule recorded slot before the stand-in and multi-claim refusals; the code refuses first.
- The ordinary "exceptions do not match" return ran before the check of a decided yield, so a decided yield could end as a restore from the rules alone.
- `undo_history` listed a refused record as one the undo restores.

## Root Cause

The refusal was added to `verifyHistoryTarget` only; the forecast queue knew only #452's marker; the candidate rule trusted a start match; the restorer's mismatch guard predates the yield.

## Proposed Solution

Refuse the batch in `undoBatch` before the destinations and `restore_available`; treat a refused record in the forecast like #452's marker and give one call-level note; yield only where exactly one candidate is left and exclude other edited occurrences' recorded slots; state the order (refusals, then `main`'s path, then the candidates) and why; give a decided yield precedence over the mismatch return; list the record in `undo_history` from the same decision.

## Non-Goals

- #659, #660, #665 and the device measurement (#673).

## Success Criteria

- Every Example below has a test carrying its marker; `spec-change.py links` returns ok; the matrix counts are re-derived (180 yield, 180 refused for a second missing slot, 240 refused through a stand-in with a count).

## Impact

- Affected specs: undo-history-discard (MODIFIED: Stale and busy protection; An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/CollisionYield.swift, SeriesExceptions.swift, EventKitManager.swift, DeleteUndo.swift, UndoManager.swift, EventKitErrorSanitizer.swift, Sources/CheICalMCP/Server.swift, mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md, and the tests named in tasks.md
