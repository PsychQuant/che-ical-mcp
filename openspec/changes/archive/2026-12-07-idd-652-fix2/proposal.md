## Why

#652 第 2 輪 verify（issue 留言 7462051098）沒有 Blocking，第 1 輪的九列都解決了，留下一個 MEDIUM 與幾個 LOW：

- **MEDIUM**：帶 Example「The release gate gives the order of the refusal」標記的測試掃整個 rules 檔，沒有讀 #550 那一節。
- #550 gate 那段：「下面的步驟都經場次自己的 id」對第 6 步（span `all`）與準備步驟不成立；「走的是第一條路」寫得像量過（這一節沒有跑過）；「有時要帶」可讀成「有時候要帶」；「（Google、Exchange）」把第二條路標成來源，沒有任何量測支持。
- 解釋子句「at that instant」有兩個先行詞，在夏令時間跳過的那一小時不成立；「At offset 0 this check does not refuse」是條件的反面，在重複的那一小時不成立。
- 不重述兩則答覆的路，理由寫得不對稱；CHANGELOG 的「the same rule」在 #532 情境不成立（#532 的 move 列照印那一天）。
- CHANGELOG 的 pin 連 `### Changed` 標題一起釘；條目把 gate 第 8 格和寫出數字位置的文字放在一起。
- wiring pin 只擋三種插值寫法。

## What Changes

- #550 gate 那段：依物件有沒有自己的重複規則寫時機（「有自己的重複規則時，必須帶」）；做 span `future` 呼叫的步驟（2、4、5、7）是照第一條路設計的，這一節還沒有跑過；第 6 步是 span `all`，兩個檢查都走不到；第二條路在 iCloud 上沒有見過、Google 與 Exchange 沒有量過、沒有步驟涵蓋。spec 加一句，Example 改寫；測試從 heading 取出那一節再檢查。
- 解釋子句改成「at the instant the digits give directly … outside an hour skipped for daylight saving」；這張 issue 改過的文字裡，offset 0 那句改成「兩種讀法是同一個瞬間時（時差是 0、又不在夏令時間切換時）不拒絕」。
- 兩則答覆的路不重述，理由一致寫成「在這種場次上都沒有量過」；README 與 `update_event` 說明點名同帳號的 `move_events_batch` span `this`，帶這個保留、不帶日期；CHANGELOG 寫明，並記下 #532 的 move 列仍照印那一天、沒有這個保留。
- CHANGELOG pin 只釘條目標題，另檢查 [Unreleased] 的 `### Changed` 後有空行；條目把 gate 第 8 格分開寫。
- wiring pin：讀出每個插值到平衡的右括號，裡面不得有 `digits` 這個字。

## Non-Goals

- 不改任何條件、順序或寫入。
- 不改 #532 move 列的文字（另行處理）；不改這張 issue 沒碰過的 offset 0 句子（spec 裡 #549 刪除那條 requirement 的第一段、CHANGELOG #549 與 #557 條目等）；#550 更新那條 requirement 的第一段因為整條在這次修改裡，一併改成「兩種讀法是同一個瞬間」。
- 不改前兩個 change 的封存內容。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 同兩條 requirement。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`、`Sources/CheICalMCP/Server.swift`（字串）；`README.md`、`README_zh-TW.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`；測試 `EditedOccurrenceAddressTests`、`EditedOccurrenceAddressWiringTests`、`FloatingFollowingUpdateTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`
