## Why

#604 verify round 2 (issue comment 7234722610), row 9: the refusal requirement says "every lookup", but `find_duplicate_events` still reads every calendar its `calendar_names` match, by design and unchanged by #604.

## What Changes

- Modify "A name and source that match more than one calendar are refused": the refusal applies to every lookup that resolves one calendar; `find_duplicate_events` is named as not such a lookup.

## Non-Goals

- Changing `find_duplicate_events`.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: the scope of the same-name refusal

## Impact

- Affected specs: `calendar-resolution`
- Affected code: none
