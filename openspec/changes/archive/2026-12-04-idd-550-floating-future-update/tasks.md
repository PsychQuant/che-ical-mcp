## 1. Refusal

- [x] 1.1 `DetachedOccurrenceSpan.readsTwoWays` (shared with #549), `floatingFollowingUpdateRefusal` and its text. Verify: `FloatingFollowingUpdateTests`; marker `spec-example: edited-occurrence-addressing / A span future update whose recurrence ID reads two ways`.
- [x] 1.2 `updateEvent` refuses with span `future`, not span `all`, before the #416 scan. Verify: `FloatingFollowingUpdateWiringTests`.

## 2. Texts

- [x] 2.1 The #532 span `future` update text in a series with no time zone (`EditedOccurrenceAddress.floatingUpdateRefused`). Verify: `EditedOccurrenceAddressTests`; marker `spec-example: edited-occurrence-addressing / Update in a series with no time zone`.
- [x] 2.2 `update_event` description (`ManifestParityTests`), both READMEs and `CHANGELOG.md` (`FloatingFollowingUpdateDocsTests`).
- [x] 2.3 Gate cell 8 and a #550 release-gate section, not blocking a tag.

## 3. Checks

- [x] 3.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name).
- [x] 3.2 Mutants, one per new branch and text, each seen red: 18 (10 code, 8 text; five re-run the shared condition after the #549 refactor), one survivor (N6) killed by a new assertion.
