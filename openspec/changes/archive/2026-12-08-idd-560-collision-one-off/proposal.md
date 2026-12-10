> Note (2026-12-10, #560): the delta of this change says the yield of idd-560-colliding-exception-yields to idd-560-yield-c is kept on a branch whose name it gives. That branch was only ever local to the implementing machine and was never pushed, so it cannot be read from the repository; the yield's text is in the archived changes idd-560-colliding-exception-yields to idd-560-yield-c. The delta is not rewritten (verify r8 row 17).

## Problem

PsychQuant/che-ical-mcp#560. The colliding edited occurrence (C) of a whole-series delete's record came back, under `idd-560-colliding-exception-yields` to `idd-560-yield-c`, as a plain series occurrence at a slot the undo had to identify, without its edit; where it could not identify that slot it refused. Checking the coordinator's row-3 correction showed a better outcome: `main` already writes every other edited occurrence back as a one-off at its start with its edit and removes every slot the record does not account for, and the only thing that goes wrong in this shape is that C's recorded slot is the first slot.

## Root Cause

`main` treats C's record as an edit of the first occurrence (its recorded slot is the anchor), so it writes no one-off for C and counts C's own vacated slot as deleted on its own.

## Proposed Solution

Strategy W (decision of 2026-12-08, a default pending the maintainer's confirmation): write C back as a one-off at its start through the same write as every other edited record, keep the first occurrence from the rule without the flag, remove every unaccounted slot as `main` does, and count the unaccounted slots less one as deleted on their own. No slot identification is needed. Refuse where no slot is unaccounted for, and keep the stand-in, two-claim and unfollowed-rule refusals, the batch whole-refusal, the notes, `undo_history` and the order of verify round 6.

## Non-Goals

- #659, #660, #665 and the device measurement (#673).

## Success Criteria

- Every Example below has a test carrying its marker; in the matrix every written-back cell's calendar is the calendar before the delete; `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: Stale and busy protection; An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/CollisionYield.swift, SeriesExceptions.swift, SeriesExceptionsUndo.swift, DeleteUndo.swift, UndoEventOutcome.swift, UndoManager.swift, Sources/CheICalMCP/Server.swift, mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md, and the tests named in tasks.md
