## Problem

PsychQuant/che-ical-mcp#560. When the record of a whole-series delete holds a plain occurrence and an occurrence edited on its own at the series' first slot (a stale `/RID=` after a whole-series move by whole periods), `main`'s undo loses the edited occurrence and reports false counts. The changes `idd-560-first-slot-claimed-twice` to `idd-560-fix4` restored such a record from the rules alone, which kept the occurrence but dropped every other recorded exception; in a two-undo chain (verify round 5) an edited occurrence deleted on its own could then not be written back by its own undo.

## Root Cause

The record names the colliding occurrence's slot wrongly (its `/RID=` is stale), so applying it removes its true slot; restoring from the rules alone avoids that by applying nothing, at the cost of the other exceptions.

## Proposed Solution

Decision of 2026-12-07 (Diagnosis follow-up https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7478325395 and decision https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7478317559): before anything is written, decide from the record which slot the colliding occurrence has (`CollisionYield.decide`). Where one is identified, only that record yields (it comes back plain at that slot without its edit) and every other exception is applied as on `main`. Where none is identified, or the record was read through a stand-in with a rule ending by count or with the edit before the stand-in, refuse: nothing written, the entry kept, `discard_id` to give it up; a batch with such a member is refused whole before any write. The delete's advance note says what the undo will do, from the same decision. The restorer checks the yield again after the write and refuses (deleting the recreated series) where it does not hold.

This supersedes the rules-alone restore of the changes `idd-560-first-slot-claimed-twice`, `idd-560-fix1`, `idd-560-fix2`, `idd-560-fix2b`, `idd-560-fix3` and `idd-560-fix4` for this record; their capture fields (`readThroughStandIn`, `anyRuleEndsByCount`) and the stand-in answer for a record restored from the rules alone stay.

## Non-Goals

- A later plain slot claimed twice (#659), the edited occurrence's own delete after the move (#660), a stale `/RID=` outside the windows and a record whose plain first occurrence was deleted or edited (#665).
- The device measurement of an occurrence's `occurrenceDate` after a whole-series move (#673).
- Rules the expansion does not follow (an nth weekday, months, weeks or days of the year, set positions) and series with more than one rule: refused.

## Success Criteria

- The two-undo chain: all six slots back, the colliding occurrence plain at its slot, the occurrence deleted on its own written back by its own undo.
- Every matrix cell without a collision equals `main`; every yield cell differs from `main` only by the yielded slot; refused cells write nothing.
- Each refused shape writes nothing, keeps its entry, names its reason without a calendar name or identifier, ends with the way on, and `discard_id` removes it.

## Impact

- Affected specs: undo-history-discard (MODIFIED: Stale and busy protection; An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/CollisionYield.swift, SeriesExceptions.swift, SeriesExceptionsUndo.swift, SeriesExceptionsStoreSource.swift, DeleteUndo.swift, UndoEventOutcome.swift, EventKitManager+UndoGuard.swift, Server.swift, mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md
