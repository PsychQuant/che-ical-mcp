> Note (2026-12-24, #626): the explanation of the miss in the Problem (the window then holds no event of the series) and in the Root Cause (once the first occurrence moves, the series has no event there) does not hold for an all-day first occurrence that still overlaps the window (one moved earlier by no more days than it lasts). There the title lookup takes only an all-day event that starts on the requested day (#364), and #578's check that the first occurrence was edited in place needs its start to be the requested start, so neither read takes the series. The CHANGELOG entry of #585 and the doc comment of `CreateRetryMovedFirst.swift` say so. The text below was changed after it was archived (in the review rounds of PR #611 and in PR #623 for #618); this note leaves it as it stands.

## Problem

A recurring `create_event` retry over a series whose first occurrence was moved on its own off the requested start, out of the 30-second window around it (for a timed one: later by more than 30 seconds, or earlier by more than its length plus 30 seconds), matches nothing and creates a second series (#585). Both reads of #578 (the title lookup and the retitled read) look only at the 30-second window around the requested start, which then holds no event of the series.

## Root Cause

`createEvent` finds an existing series only through an event in the start window. Once the first occurrence moves, the series has no event there, and nothing else names it.

## Proposed Solution

- `CreateRetryIdentity.secondSlot` (pure): the second slot of the request's own rule (#503's expander, in the request's zone; all-day in this Mac's zone), nil for a rule the expander does not follow or a slot four years or more away.
- `CreateRetryIdentity.movedFirstOccurrence` (pure): over the window at that slot in the request's calendar, the series an event names (its bare identifier with rules, or the part before `/RID=`), taken only when the series object (unrefreshed) reads with rules, the requested title and kind, shows its first occurrence away from the requested start, and #503's first-slot proof (`wholeSeriesBaseline`, never through a stand-in) puts its first slot at the requested start. Every unproven step or thrown lookup failure answers nil; the series object must be in the request's calendar.
- `createEvent`: after the title lookup and the retitled read missed, for a recurring request, before any write; a non-nil answer throws `createRetryMovedFirstOccurrence`, writing nothing; nil goes on to `main`'s create.

## Non-Goals

- A first occurrence deleted rather than moved, a series without an occurrence at the request's second slot (a second occurrence also moved or deleted, another rule that misses that slot), a request whose own rule has no second slot there (a count of 1, an end before it, `excluded_occurrence_dates` holding it), a rule the expander does not follow: `main`'s create, unchanged.
- Comparing rules: as in #578, a same-titled series of another rule with an occurrence at the request's second slot, whose first slot is proven at the requested start, is refused too.
- Device measurement: not done; the shapes are a release gate.

## Success Criteria

- Pure tests of the decision, the second slot and the proof on the moved shapes; handler tests of the refusal and of the unproven shapes (detached object, no `/RID=`, unknown title, a series object in another calendar) answering what `main` answers; wiring pins.

## Capabilities

### Modified Capabilities

- `create-retry-edited-first-occurrence`: a recurring retry over a first occurrence moved on its own.

## Impact

- Affected specs: `create-retry-edited-first-occurrence`
- Affected code: `Sources/CheICalMCP/EventKit/CreateRetryMovedFirst.swift` (new), `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/Server.swift` (descriptions), tests, `CHANGELOG.md`, README files, `.claude/rules/mcp-binary-version-testing.md`
