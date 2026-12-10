## Why

#667 第 1 輪 verify（issue 留言 7546532969）：0 個 blocking，6 列範圍內的修正，沒有一列改變拒絕、順序、寫入或 server 回傳的字串。

- #667 的 CHANGELOG 條目說 docs 測試只在被換掉的片語所屬的章節或條目裡檢查，但這次新加的反向 pin（第 8 格、#549 gate 最後一句、zh README 的片語）檢查整份檔案；#550 gate 測試的註解仍說換掉的句子整份文件都不在。
- 封存的 tasks 把一項標成「No executable check」，但把這個 change 列進 `ArchivedChangesDocsTests` 就會逐字比對它的兩條 requirement。
- 第二條路的測試測的是兩條路共用的條件；新 Example 的第 2、3 列是第二條路選不到的組合，第 1 列與既有斷言重複。
- gate 說 `/RID=` 數字在「它的識別碼」，程式也讀外部識別碼，經系列 id 時只有外部識別碼帶得到；#550 requirement 開頭的 SHALL 比同一條 requirement 描述的第二條路窄；「sentence → passage」只改了刪除那一邊。
- #550 gate 的前提「在時差不是 0 的 Mac 上」、#553 gate 的最後一句，與 F5 是同一種寫法。
- 改寫後的 #549 CHANGELOG 條目沒有 pin。

## What Changes

- 新的測試 helper `DocSections`（`Tests/CheICalMCPTests/Helpers`），兩個 docs 類別共用：第 8 格的反向 pin 只看 #532 那一節，#549 最後一句的只看 #549 那一節，zh README 的只看那兩段；#667 的 CHANGELOG 句子改成剛好說出哪些是限定範圍的；#550 gate 測試的註解照它現在檢查的寫。
- `ArchivedChangesDocsTests` 列出 `idd-667-floating-refusal-texts-low-findings` 與 `idd-667-fix1`，前者的兩條 requirement 由後者取代；前者封存的 tasks 加一則有日期的註記，說「No executable check」那一行不成立（只增不改）。
- 第二條路的測試與 Example 改名為它們測的東西（共用的條件）；列改成第二條路經系列 id 選得到的形狀（場次識別碼是 `S`、外部識別碼帶 `/RID=`，回報與沒回報為單獨修改過）；拿掉與既有斷言重複的那一列；測試註解點名釘住這條路的兩個 wiring pin。
- gate 寫出程式讀的兩個識別碼；#550 requirement 開頭的 SHALL 涵蓋第二條路；更新那一邊的「sentence」改成「passage」，並指對段落。
- #550 gate 的前提把時差綁到場次 `/RID=` 數字給的時刻；#553 gate 最後一句同改（同一個條件：#503 的檢查在這台 Mac 的時區展開規則，把 `/RID=` 當瞬間比，那個時刻時差為 0 時找不到不在規則上的場次，#645）。
- #549 條目加 pin（一次的正面 pin，與只看那個條目的反向 pin）。
- `DetachedOccurrenceSpan` 的註解：要日期這件事出自 PR #648 r3，不點名工具才是維護者的決定。

## Non-Goals

- 不改任何條件、順序、寫入或 server 字串。
- 不改其他地方「offset 0」的寫法（verify INFO 20 列出的 CHANGELOG #553/#557 條目、tool 說明、manifest、undo-history-discard 規格、#557 gate、程式註解）；另開 issue 追蹤。
- 不改 #532 move 列（#666）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 兩條 requirement（span future 文字那一條的更新段落稱呼，#550 的更新拒絕）。

## Impact

- Affected specs: `edited-occurrence-addressing`
- Affected code: `Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift`（只改註解）；`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`；封存的 `idd-667-floating-refusal-texts-low-findings/tasks.md`（加註記）；測試 `Helpers/DocSections.swift`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests`、`FloatingFollowingUpdateTests`、`DeletedOccurrenceTwoReadingsTests`、`ArchivedChangesDocsTests`
