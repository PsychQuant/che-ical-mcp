> Note (2026-12-10, #669 verify round 1 and 2): after this change was archived, verify round 1 replaced two parts of the stale-read run that What Changes describes: step d no longer stops when the Calendar app does not ask which occurrences (that is recorded locally, and step e's `--cli` reads decide whether the series moved), and GC and GD are no longer deleted after a `--cli` `list_events` of each shows only T's events (that read finds T's events, which are deleted by id, and `delete_calendar` with `require_empty: true` decides whether each calendar is deleted). Round 1 also added a dated note to `idd-658-fix3/tasks.md`, so five archived files of #658 carry one, not the four listed below, and the Non-Goal's "its tasks file is left as archived" now holds for its entries only. Verify round 2 corrected round 1's clean-up step 3: the refusal is matched by how the answer's `message` begins, and on any other error answer the calendar is not deleted again either. The text below is as archived.

## Why

The fourth verify round of #658 left LOW and INFO findings on the series rename guard (#537), all confirmed in the diagnosis of #669: the stale-read run of the #537 gate leaves two delete calls, two answer texts, the reporting formats and step d's premise and clean-up ambiguous; the archived #658 records lack notes on what later rounds replaced; one docs assertion cannot fail; and every copy of the freshness sentence says "since the last refresh" and "once more", while the code clears the stale mark when the refresh is asked for (not when it finishes) and, on a missed calendar, marks the store stale and reads again.

## What Changes

- Spec `undo-history-discard`, requirement "The occurrence slot check follows a series this server renamed": the refresh parenthesis says the refresh is asked for only when a call of this server marked the store stale since a refresh was last asked for, that the mark is cleared when the refresh is asked for and not when it finishes, and that a read that missed the calendar marks the store stale and reads again, which asks for a refresh then. Nothing else in the requirement changes. The CHANGELOG #537 entry, the #537 gate (both copies), the comments under `Sources/` and one test message say the same.
- The #537 gate's stale-read run: step b names the identifier and `occurrence_date` of both delete calls; both results speak of the `message` of step f's answer; the reporting rule has two closed formats (A: the run reached step f, B: the run stopped at step X); step d marks the split from a later occurrence as inferred and unmeasured and stops when the Calendar app does not ask which occurrences; GC and GD are deleted only after a `--cli` `list_events` of each shows only T's events.
- The main #537 gate sequence gets a sentence on what may go into the public issue.
- The one-line docs of `refreshIfNeeded` and `markNeedsRefresh` say what the code does.
- Archived records of #658: dated notes added to `idd-658-fix1/tasks.md`, `idd-658-fix2/proposal.md` and `tasks.md`, and `idd-658-fix3/proposal.md`.
- Tests: `SeriesRenameDocsTests` replaces the assertion that the requirement slice is shorter than the file with one that fails when the slice is cut short, pins the new wording, the superseded fix3 delta and scoped negatives for the replaced phrases; `ArchivedChangesDocsTests` lists this change and records `idd-658-fix3`'s requirement as superseded.

## Non-Goals

- Any change to what the binary does: every changed line under `Sources/` is a comment.
- Running the release gate on a device.
- Rewording archived entries or archived spec deltas: archived records get dated notes only. The archived tasks entry 1.1 of `idd-658-fix3` describes the wording this change replaces; the note on that change's proposal says so, and its tasks file is left as archived.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the refresh parenthesis of the rename requirement.

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift` (comments), `CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`, `Tests/CheICalMCPTests/SeriesRenameDocsTests.swift`, `Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`, `Tests/CheICalMCPTests/OccurrenceOriginWiringTests.swift`, archived records under `openspec/changes/archive/` of `idd-658-fix1`, `idd-658-fix2` and `idd-658-fix3`

ASSUMPTION: the proposal and tasks are written in English, as the archived changes of #537 and #658 that modify the same requirement are; `spectra analyze` flags this against the `tw` locale (warning only).
