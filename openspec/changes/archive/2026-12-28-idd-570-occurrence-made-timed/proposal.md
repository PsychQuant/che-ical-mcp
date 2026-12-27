## Problem

One occurrence of an all-day series made timed with `update_event` and span `this` is stored later or earlier than asked by the UTC offset of the time zone the server runs in: 10:00 in Asia/Taipei is stored as 18:00, and the answer says `updated` (#570).

## Root Cause

EventKit shifts an occurrence that one save both splits off its series and makes timed. An occurrence that is already split off is stored right.

## Proposed Solution

Read the occurrence after the save. Where its times are not the ones asked for, write them once more and read it again. When that does not succeed, say so.

## Non-Goals

- A timed occurrence made all-day, which stays refused (#564).
- Another way for an Exchange account, which refuses the second write.

## Success Criteria

- On iCloud every shape measured in the Diagnosis reads back as asked, and on Exchange the answer is not `updated`.

## Impact

- Affected specs: `timed-occurrence-all-day`
- Affected code: Sources/CheICalMCP/EventKit/SplitOccurrenceTimes.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Tests/CheICalMCPTests/SplitOccurrenceTimesTests.swift, README.md, README_zh-TW.md, CHANGELOG.md
