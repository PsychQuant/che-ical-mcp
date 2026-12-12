> Note (2026-12-07, #658): each heading from `1b` to `1e` names the PR #655 verify round whose findings its entries address; the entries of `1e` answer round 4's findings and were verified in round 5. Entries 1.4 and 1.5 were corrected by #658 (1.4 on 2026-12-06 and twice on 2026-12-07, 1.5 twice on 2026-12-07); each keeps its first wording in brackets.

## 1. The name table

- [x] 1.1 `SeriesRecreations.noteRename(from:to:externalIdentifier:)`: a link from the old name to the new one, without `/RID=`; nothing for an identifier `identifierChanged` does not count. Verify: `SeriesRenameTests`; markers `spec-example: undo-history-discard / A rename is noted as a name of the same series`, `… / No name is noted for an unchanged identifier`, `… / An occurrence known by its external identifier only holds the slot`, `… / A recreated series renamed by a move holds the slot`.

## 1b. PR #655 round 1

- [x] 1.2 Renames apart from the recreation links; `aliases(of:)` walks by event identifier; the check appends them to `main`'s names; a renamed UID only in its calendar (`SeriesAlias.idsForCheck`, `renamedAliases(of:in:)`); renames noted for a series only and once. Verify: `SeriesRenameTests`; markers `… / A rename that keeps the UID still leads to the next one`, `… / A rename never hides a name main reaches`, `… / A series in another calendar sharing the UID does not hold the slot`, `… / The check compares main's names first and scopes a renamed UID to its calendar`.

## 1c. PR #655 round 2

- [x] 1.3 The alias walk moves on by event identifier only (its own recreation walk, not `main`'s `recreations(of:)`); walking and returning are separate, so a rename back to a walked identifier is returned with its UID and calendar; a renamed UID counts only while the renamed series is found in that calendar at the check (`idsForCheck(listedIn:calendarOfEvent:)`; a failed lookup counts as not there); at most 512 renames. Verify: `SeriesRenameTests`; markers `… / A renamed name does not reach an unrelated series through a shared UID`, `… / A rename back to a known event identifier keeps its new UID`, `… / A renamed UID stops counting once the series left the calendar`. The always-true `renamed.eventIdentifier != nil` guard of round 2 was removed.

## 1d. PR #655 round 3

- [x] 1.4 The alias walk starts at the recorded series' own event identifier only (not at names `main` reaches, which may be by UID) and returns only names reached through at least one rename; a renamed UID counts only while the renamed series is in that calendar and reads back with that UID (`EventPlace`, `idsForCheck(listedIn:place:)`); `seriesHoldsSlot` lists the holders before the renamed names are looked up (a refresh, when one is asked for, is normally asked by the read of the recorded calendar just before the check, and runs in the background; see the requirement for when) [corrected by #658: this entry first read "lists the holders (and refreshes) before the renamed names are looked up"]. Mutants of this round: 16 (10 code, 6 text) and one added test for a survivor (P7); P3 (both external identifiers nil counting as equal) is equivalent: the returned external identifier is nil either way. Verify: `SeriesRenameTests`; markers `… / A renamed UID stops counting once the series reads back with another UID`, `… / A series main reaches only by UID does not start the rename walk`.

## 1e. PR #655 round 4 (texts only, maintainer decision)

- [x] 1.5 Not covered: a UID-only record whether the rename came before or after the recreation, and a series back in A under the UID a rename noted in B, having kept its identifiers on the way back, whose holder is told only by that UID [corrected by #658: this entry first read "a series renamed in B and moved back unchanged whose holder is told only by the new UID"]; the cap described as 512 distinct renames by first noting; the refresh described as it runs (only after this server wrote, in the background) [as round 4 described it; #658 later wrote which read asks for it and when, see the requirement]; #435 says both identifiers changed. No code changed. Verify: `SeriesRenameDocsTests`.

## 2. The five writes

- [x] 2.1 `EventKitManager.noteSeriesRename` and its five calls, before each `.sameEvent` rewrite. Verify: `SeriesRenameWiringTests`; marker `spec-example: undo-history-discard / The renaming writes note the name before they move the records`.

## 3. Texts

- [x] 3.1 Both READMEs and `CHANGELOG.md` (`SeriesRenameDocsTests`); a #537 release-gate section, not blocking a tag.

## 4. Checks

- [x] 4.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name).
- [x] 4.2 Mutants, one per new branch, site and text, each seen red.
