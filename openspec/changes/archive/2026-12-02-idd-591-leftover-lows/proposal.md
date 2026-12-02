## Problem

The verifies of PRs #581, #583, #582, #586, #587, #589, #592 and #603 left LOW items (#591). Among them, the THEN of the scenario "Delete of one occurrence (#244)" in `undo-history-discard` says the undo writes nothing "when the series already holds that slot", while the scenario it points to ("Occurrence delete whose slot the series already holds") applies only when the record names the series and the slot its rule gave the occurrence; a record that does not name its series has a scenario of its own (#321).

## Proposed Solution

- The THEN names the condition: when the record names the series and the slot its rule gave the occurrence, and the series already holds that slot, the undo writes nothing.
- The other #591 items are tests, comments, documents and two behaviour-neutral source cleanups, listed in tasks.md. The #588 kind check and the #592 error keying wait for a maintainer decision; the two #582 device items stay open.

## Non-Goals

- Any change to what an undo or a redo writes, keeps or discards. The redo refusal of a completion is reworded only.
- The archived #573 proposal's Non-Goals line, which was a record of that change.

## Success Criteria

- Every `(the scenario "…")` reference in "Stale and busy protection" names an existing heading exactly.
- Each pin added for #591 goes red on the escape its item names.
