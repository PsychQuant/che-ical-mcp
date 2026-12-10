## Why

#652 第 4 輪 verify（issue 留言 7469368765）只留下 LOW 與 INFO，為了讓合併的 commit 就是審過的那一個，沒有在那個 branch 上改，改由 #667 追蹤。這七項都是文字或 pin 範圍的缺口，沒有一項改變拒絕或寫入的條件。

- #550 的 requirement、它的 gate Example 與 gate 那一段說第二條路「只有在 `occurrence_date` 選到 store 回報為單獨修改過的場次時」才會拒絕。程式的 `readsTwoWays` 先看 `addressesOneOccurrence(identifier:isDetached:)`，傳的是呼叫者的 id，所以呼叫者的 id 本身帶 `/RID=`（場次自己的 id 解析成帶規則的物件）時也會拒絕，不論選到的場次怎麼回報。沒有 store 被看到這樣回報。
- #549 那段刪除文字有三句，spec 仍叫它「That sentence」；更新那一邊叫「one passage」。
- zh 的 README（兩段）、gate 第 8 格、CHANGELOG #652 條目與 `EditedOccurrenceAddress.swift` 的一個註解，把「時差是 0、又不在夏令時間切換時」寫得像「同一個瞬間」的定義；英文寫的是例子（as at offset 0 …）。CHANGELOG #549 條目的「those digits」沒有先行詞。
- 兩則拒絕訊息描述同一帳號內的搬移時不點名工具，README 與 `update_event` 說明點名 `move_events_batch`。維護者 2026-12-09 採用預設：拒絕訊息維持不點名，把理由寫下來。
- #549 gate 最後一句說「在時差為 0 的 Mac 上」第 2 步不會被拒絕，沒有說是哪個時刻的時差。
- `FloatingFollowingUpdateDocsTests` 的 #550 gate 測試在整份 rules 檔裡禁止一般性的片語，CHANGELOG 的一個斷言也在整份檔案禁止「(the same rule)」，之後在別的章節加一句正確的話也會讓測試失敗。
- #550 的 requirement 沒有寫拒絕訊息帶的那一句（兩條路各通往哪裡）；第 6 步被說成「兩個檢查都走不到」，那一段描述的是一個檢查、兩條路。

## What Changes

- #550 requirement、它的 gate Example 與 gate 那一段：第二條路在 `occurrence_date` 選到回報為單獨修改過的場次，或呼叫者的 id 本身帶 `/RID=` 時拒絕；兩種情形都只在那個場次是計時、本身沒有時區，而且它的 `/RID=` 數字讀成兩種時刻時拒絕。新增 Example「The second path reads the caller's identifier」與它的測試。
- #550 requirement：寫出兩條路各通往哪裡；寫明拒絕訊息不點名 `move_events_batch` 的理由（同一帳號內那條路要一個呼叫者得自己算出的 `occurrence_dates` 日期，PR #648 r3）。「neither check」改成「neither path of this check」，gate 同改。
- 「Span future refusals say what the identifier takes」那條 requirement：「That sentence SHALL NOT …」改成「That passage SHALL NOT …」。
- zh README 兩段、gate 第 8 格：時差是 0 改寫成例子；CHANGELOG #652 條目改成「as at offset 0」；`EditedOccurrenceAddress.swift` 的註解同改；#549 條目改成「its `/RID=` digits」。
- #549 gate 最後一句：時差是那個場次 `/RID=` 數字給的時刻的時差。
- `EditedOccurrenceAddress` 與 `DetachedOccurrenceSpan` 的註解寫出拒絕訊息不點名 `move_events_batch` 的理由。
- `FloatingFollowingUpdateDocsTests`：被換掉的 #550 片語只在 #550 那一節檢查，第 8 格的片語只在 #532 那一節檢查；「(the same rule)」只在 #652 條目裡檢查。
- CHANGELOG 新增 #667 條目（只改文字）。

## Non-Goals

- 不改任何條件、順序、寫入或 server 回傳的字串（維護者 2026-12-09 的決定：拒絕訊息維持不點名工具）。
- 不改 #532 move 列的文字（#666，等這次合併之後做）。
- 不在裝置上量測第二條路或 `move_events_batch` 那條路。
- 不改之前的 change 的封存內容。

ASSUMPTION: #553 gate 最後一句「在時差為 0 的 Mac 上」（#645）有同樣的形狀，但它是 #503 的另一個檢查，這次不改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 兩條 requirement（span future 文字那一條的 #549 段落稱呼，#550 的更新拒絕）。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift`、`Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`（只改註解）；`README_zh-TW.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`；測試 `FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`、`FloatingFollowingUpdateTests`
