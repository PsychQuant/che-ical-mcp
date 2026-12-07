## Problem

PsychQuant/che-ical-mcp#560 verify round 7 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7494489294). Strategy W, which the maintainer confirmed on 2026-12-08 (https://github.com/PsychQuant/che-ical-mcp/issues/560#issuecomment-7495201474), writes the colliding edited occurrence back as a one-off and counts the slots it removes less one. That rests on a premise the spec stated without a condition: that the slot the occurrence left is one of the slots the record does not account for. The premise fails when the occurrence's own slot lies outside the windows, which makes a duplicate and a count one too low, and after a whole move earlier read through a stand-in, which makes a count one too low. Several texts also kept yield-era wording.

## Root Cause

The record holds the edited occurrence's start, not the slot it left, and the decision did not check either case.

## Proposed Solution

Refuse when the edited occurrence starts outside the windows (past their end, or between a count rule's two windows). For a record read through a stand-in, also refuse when the occurrence does not start at an unaccounted slot. The post-write net checks both again. Split the refusal reason into its causes. State the premise with its condition, the cases the checks do not tell apart, and the #665 history on every surface.

## Non-Goals

- #659, #660, #665, and what a delete through a stand-in removes (#662).

## Success Criteria

- Every Example below has a test that carries its marker.
- The matrix counts are unchanged and are re-derived under the new checks.
- `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: Stale and busy protection; An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: Sources/CheICalMCP/EventKit/CollisionYield.swift, SeriesExceptions.swift, EventKitManager+UndoGuard.swift, EventKitErrorSanitizer.swift, Sources/CheICalMCP/Server.swift, mcpb/manifest.json, README.md, README_zh-TW.md, CHANGELOG.md, .claude/rules/mcp-binary-version-testing.md, and the tests named in tasks.md
