## Problem

In a timed series with no time zone, `delete_event` with span `future` through the identifier of an occurrence edited on its own answered `deleted`, removed the later occurrences and left that occurrence itself (measured on iCloud, an occurrence edited in place and one moved later; PsychQuant/che-ical-mcp#549).

## Root Cause

The server makes one remove there (`eventStore.remove(occurrence, span: .futureEvents)`); what the store keeps is its own. Such an occurrence's `/RID=` is an instant or its slot's wall-clock time written as UTC (#539), and on a Mac not at offset 0 the two are different instants. Which comparison in the store leaves the occurrence was not separated.

## Proposed Solution

By the rule of #557 (accept only what both readings accept, never more than `main`), refuse that delete, writing nothing, when the occurrence is timed, has no time zone of its own and its `/RID=` reads as two different instants on this Mac. The check reads the object removed and runs where verify r6's refusal runs: `delete_event` span `future`, the #428 route of `delete_event` span `all`, and the #436 route of `delete_events_batch` span `all` with its dry run. The refusal names span `this` and the route of the update refusals. The #532 span `future` delete text in such a series says this in place of the known-defect sentence.

## Non-Goals

- Deleting the leftover occurrence after the remove: depends on unmeasured EventKit behaviour.
- `delete_events_batch` with span `future` through such an identifier (#647): its row accounting (#452) changes with a refused row.
- #550 (the same digits after the series gets a zone): its clarity rows are open.

## Capabilities

### Modified Capabilities

- `edited-occurrence-addressing`: the span `future` delete text in a series with no time zone; the refusal of the delete itself.

## Impact

- Affected code: `DetachedOccurrenceSpan.swift`, `FirstRemainingOccurrence.swift`, `EventKitManager.swift`, `EventBatchDeletionSource.swift`, `EditedOccurrenceAddress.swift`, `Server.swift`.
- Tests: `FloatingFollowingDeleteTests`, `FloatingFollowingDeleteWiringTests`, `FloatingFollowingDeleteDocsTests`; pins rewritten in `DetachedOccurrenceSpanTests`, `EditedOccurrenceAddressTests`, `ManifestParityTests`.
- Texts: both READMEs, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`.
