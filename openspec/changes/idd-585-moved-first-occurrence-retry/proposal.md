## Problem

A recurring `create_event` retry over a series whose first occurrence was moved on its own off the requested start (more than 30 seconds) matches nothing and creates a second series (#585). Both reads of #578 (the title lookup and the retitled read) look only at the 30-second window around the requested start, which then holds no event of the series.

## Root Cause

`createEvent` finds an existing series only through an event in the start window. Once the first occurrence moves, the series has no event there, and nothing else names it.

## Proposed Solution

- `CreateRetryIdentity.secondSlot` (pure): the second slot of the request's own rule (#503's expander, in the request's zone; all-day in this Mac's zone), nil for a rule the expander does not follow or a slot four years or more away.
- `CreateRetryIdentity.movedFirstOccurrence` (pure): over the window at that slot in the request's calendar, the series an event names (its bare identifier with rules, or the part before `/RID=`), taken only when the series object (unrefreshed) reads with rules, the requested title and kind, shows its first occurrence away from the requested start, and #503's first-slot proof (`wholeSeriesBaseline`, never through a stand-in) puts its first slot at the requested start. Every unproven step or raise answers nil.
- `createEvent`: after the title lookup and the retitled read missed, for a recurring request, before any write; a non-nil answer throws `createRetryMovedFirstOccurrence`, writing nothing; nil goes on to `main`'s create.

## Non-Goals

- A first occurrence deleted rather than moved, a second occurrence also moved or deleted, an existing series of another rule, a rule the expander does not follow: `main`'s create, unchanged.
- Device measurement: not done; the shapes are a release gate.

## Success Criteria

- Pure tests of the decision, the second slot and the proof on the moved shapes; handler tests of the refusal and of the unproven shapes (detached object, no `/RID=`, unknown title) answering what `main` answers; wiring pins.

## Capabilities

### Modified Capabilities

- `create-retry-edited-first-occurrence`: a recurring retry over a first occurrence moved on its own.

## Impact

- Affected specs: `create-retry-edited-first-occurrence`
- Affected code: `Sources/CheICalMCP/EventKit/CreateRetryMovedFirst.swift` (new), `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`, tests, `CHANGELOG.md`, README files, `.claude/rules/mcp-binary-version-testing.md`
