## Why

#666：沒有時區的計時系列裡，`move_events_batch` 一列被 #532 拒絕時（系列識別碼加一天指到單獨修改過的場次），訊息給出那個場次的識別碼與要填的日期，卻沒有說這個搬移沒有量過。同一個場次的 #532 更新訊息（`floatingUpdateRefused`，#652）、README 與 `update_event` 的說明都說：`calendar_name` 那一則給的搬移（`move_events_batch` 的 span `this`）在 `/RID=` 讀成兩種的場次上沒有量過。兩則 server 文字對同一條路說法不一。#532 的 release gate 也沒有沒有時區的系列的搬移格（第 8 格只做更新與刪除，第 11 格是有時區的系列）。維護者採用 Diagnosis 的選項 (a)（issue 留言 7571216523）。

## What Changes

- 沒有時區的計時系列（`request.isFloating`）裡，#532 的 move row 拒絕（一個場次與多個場次兩種）在 `Nothing was moved.` 之前加一句：`In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways.`。不寫日期、不點名工具、不提 #549 或 #550、不寫 `original date`。有時區的系列與全天系列不加。
- `move_events_batch` 的說明在它的 #532 句子之後加同一個說明。
- 兩份 README 的 #532 move row 那一點加同一個說明。
- CHANGELOG `[Unreleased]` 加 #666 的條目（只改措辭）。#652 條目與它的 pin 不動。
- `ArchivedChangesDocsTests` 列出這個 change。

## Non-Goals

- 不改搬移、拒絕或寫入的行為；不量搬移（那是 #652 的 Residue，要裝置上跑）。
- 不改 #426 `calendar_name` 拒絕（`occurrenceCalendarReason`）的文字；另開 issue。
- 不改 #667 修改過的兩條 requirement。
- 不加 design：只是一句措辭與它的文件。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: requirement「Move row names event_ids and the start day」（加這一句的 SHALL 與新的 Example），requirement「Series identifier and day do not address an edited occurrence」（只改 Example「Floating series by start only」的 move row 文字）。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/Server.swift`（`move_events_batch` 說明）；`README.md`、`README_zh-TW.md`、`CHANGELOG.md`；測試 `EditedOccurrenceAddressTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`（或新的 docs 測試）、`ArchivedChangesDocsTests`
