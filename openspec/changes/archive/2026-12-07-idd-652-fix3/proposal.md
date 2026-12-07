## Why

#652 第 3 輪 verify（issue 留言 7466296613）：兩個 MEDIUM 與幾個 LOW。

- **MEDIUM（wiring pin）**：帶 Example「The search reads no slot」標記的測試，把字面值連插值一起遮掉再數 `digits`，再加一個只找 `\(`、照字元配對括號的掃描；raw string 的 `\#(digits)` 與插值裡含 `")"` 字串的寫法都漏掉，main 的計數抓得到。`SourceScan.codeOnly` 遮掉字面值的文字、保留 `\( )` 與 `\#…( )` 裡的程式碼，一次計數就涵蓋。
- **MEDIUM（同一個檢查兩種寫法）**：#550 的 requirement 改成「兩種讀法是同一個瞬間時不拒絕」，#549 的 requirement、它的 Scenario、CHANGELOG #549 條目、#549 拒絕上方的註解與 #549 gate 的最後一句仍說「時差是 0 就不拒絕」「時差不是 0 就拒絕」。`readsTwoWays` 是同一個檢查；依程式的算法，Europe/London 在秋天重複的那一小時裡時差為 0 也會讀成兩個瞬間、春天跳過的時段裡時差不為 0 也可能讀成同一個瞬間（從程式的算式推得，不是裝置量測）。
- #550 gate 與 spec Example 說第二條路「在 iCloud 上沒有見過」：經系列 id 加 `occurrence_date` 在 iCloud 上每次都走第二條路；沒見過的是這條路上的拒絕（查找不會選到單獨修改過的場次，#532）。步驟也要點名：會拒絕的、對照、走不到的。
- gate 第 8 格「那兩條路」沒有先行詞；spec 與第 8 格把多句的文字叫「一句」。
- #532 的 move 列照給那條搬移、沒有「沒量過」的保留，沒有 issue 追蹤（第 2 輪 proposal 寫「另行處理」）。現在由 #666 追蹤。
- 解釋子句沒說哪個時間要在跳過的時段之外；zh 的「除外」比 en 說得滿。

## What Changes

- wiring pin：`count("digits", in: SourceScan.codeOnly(source)) == 3`，與 main 相同的數字；拿掉這條 branch 自己加的 `interpolations(in:)` 與它的自我測試。
- #549 的 requirement 與 Scenario、CHANGELOG #549 條目、`DetachedOccurrenceSpan` 的註解、#549 gate 的最後一句改成兩種讀法的寫法。
- 解釋子句：「那些數字給的牆上時間在這台 Mac 上只出現一次、不被夏令時間切換跳過或重複，而且那時與 UTC 的時差不是 0 時，就是如此」（en 同義）。
- #550 gate 那段與 spec Example：會拒絕的是第 2、7 步與第 4 步讀回 null 的那一支；第 5 步是對照；第 6 步兩個檢查都走不到；第二條路只有在 `occurrence_date` 選到單獨修改過的場次時才會拒絕，經系列 id 在 iCloud 上不會選到（#532），場次自己的 id 解析成帶規則的物件在 iCloud 上沒見過。
- 第 8 格寫出是重複規則那一則與 `calendar_name` 那一則的路；「一句」改成「一段」。
- CHANGELOG 一句話說明拒絕訊息描述那條搬移但不點名工具、README 與 `update_event` 說明點名；#532 的 move 列由 #666 追蹤。

## Non-Goals

- 不改任何條件、順序或寫入；不改 #532 move 列的文字（#666）。
- #553、#557、#539 的文字描述的是別的檢查（#503 的拒絕、四個讀者、undo 讀 `/RID=`），不在這次範圍。gate 裡「在時差不是 0 的 Mac 上做」是量測環境的要求，保留。
- 不改前三個 change 的封存內容。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 三條 requirement（#532 的 span future 文字、#549 的刪除拒絕、#550 的更新拒絕）。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`、`Sources/CheICalMCP/Server.swift`（字串與註解）；`README.md`、`README_zh-TW.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`；測試 `EditedOccurrenceAddressTests`、`EditedOccurrenceAddressWiringTests`、`ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`
