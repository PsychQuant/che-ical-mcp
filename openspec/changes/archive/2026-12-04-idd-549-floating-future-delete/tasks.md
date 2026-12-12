## 1. Refusal

- [x] 1.1 `DetachedOccurrenceSpan.floatingFollowingDeleteRefusal` and its text. Verify: `FloatingFollowingDeleteTests`; marker `spec-example: edited-occurrence-addressing / A span future delete whose recurrence ID reads two ways`.
- [x] 1.2 `followingDeleteRefusal` (verify r6's refusal, then #549's) read by `deleteEvent` span `future`, the #436 route and its dry run. Verify: `FloatingFollowingDeleteWiringTests`; two pins rewritten in `DetachedOccurrenceSpanTests`.

## 2. Texts

- [x] 2.1 The #532 span `future` delete text in a series with no time zone (`EditedOccurrenceAddress.floatingRefused`). Verify: `EditedOccurrenceAddressTests`; marker `spec-example: edited-occurrence-addressing / Delete in a series with no time zone`.
- [x] 2.2 `delete_event` and `delete_events_batch` descriptions, pinned in `ManifestParityTests`; both READMEs and `CHANGELOG.md`, pinned in `FloatingFollowingDeleteDocsTests`.
- [x] 2.3 Gate cell 8 and a #549 release-gate section in `.claude/rules/mcp-binary-version-testing.md`, not blocking a tag.

## 3. Checks

- [x] 3.1 Full suite in the host zone, `TZ=UTC`, `TZ=America/Los_Angeles`; removed-test check by (file, name).
- [x] 3.2 Mutants, one per new branch and text, each seen red: 22 (12 code, 10 text), none survived.
