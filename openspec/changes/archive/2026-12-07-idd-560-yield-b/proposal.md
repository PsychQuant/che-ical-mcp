## Problem

PsychQuant/che-ical-mcp#560. `idd-560-colliding-exception-yields` says the decision takes `main`'s path "when a kept or edited recorded slot or the series' first slot is not a slot of the recorded rule". The code checks only kept and edited slots: a series start the rule does not give is a rule the expansion does not follow, which is refused. The clause on the start could not be reached (a mutant removing it survived), and was removed.

## Root Cause

The rule's expansion starts at the series start, or answers that it does not follow the rule; it never gives slots that omit the start.

## Proposed Solution

State (a) for kept and edited slots only, say that a start the rule does not give falls under (c), and add an Example the existing `CollisionYieldTests.testEachClauseOfMainsFirstCheckGivesMainsPath` exercises.

## Non-Goals

- Any change of behaviour.

## Success Criteria

- The requirement says what `CollisionYield.decide` does; `spec-change.py links` returns ok.

## Impact

- Affected specs: undo-history-discard (MODIFIED: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo)
- Affected code: none (Tests/CheICalMCPTests/CollisionYieldTests.swift marker)
