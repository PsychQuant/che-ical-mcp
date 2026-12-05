## Problem

Through the identifier of an occurrence edited on its own whose `/RID=` digits were its slot's wall-clock time written as UTC (#539), `update_event` with span `future` moved the later occurrences of the series to another day (measured on iCloud, a Mac in Asia/Taipei; PsychQuant/che-ical-mcp#550).

## Root Cause

The save from that occurrence starts a new series where the store reads those digits; the server reads nothing about it. On a Mac not at offset 0 the digits read as an instant and as wall-clock time give two different instants.

## Proposed Solution

The maintainer's decision on #550: a refusal closes the issue. Refuse `update_event` span `future` through such an occurrence, writing nothing, on the condition of the #549 delete refusal (`readsTwoWays`), before the #416 scan. The #532 update text in a series with no time zone says this.

## Non-Goals

- Writing from such an occurrence without moving the later ones (a later issue, per the decision).
- An occurrence that reads back with a time zone of its own: placement on the rule's slots (#557).
- Span `all`; `delete_event` (#549).

## Capabilities

### Modified Capabilities

- `edited-occurrence-addressing`: the span `future` update text in a series with no time zone; the refusal of the update.

## Impact

- Affected code: `DetachedOccurrenceSpan.swift`, `EventKitManager.swift`, `EditedOccurrenceAddress.swift`, `Server.swift`.
- Tests: `FloatingFollowingUpdateTests`, `FloatingFollowingUpdateWiringTests`, `FloatingFollowingUpdateDocsTests`; `EditedOccurrenceAddressTests` and `ManifestParityTests` pins.
- Texts: both READMEs, `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`.
