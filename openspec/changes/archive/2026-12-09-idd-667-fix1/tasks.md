> Note (2026-12-24, #680): task 2.4 says that `ArchivedChangesDocsTests` compares the two requirements of the first change word for word. It checks that the heading of each of the two requirements of `idd-667-floating-refusal-texts-low-findings` occurs once in the canonical spec, skips the comparison of their bodies as superseded, and compares the canonical spec, word for word, with the delta of `idd-667-fix1` (task 1.3). The entries below are as archived.

## 1. 測試先行（紅）

- [x] 1.1 `FloatingFollowingUpdateTests.testTheSecondPathReadsTheCallersIdentifier` 改名為 `testTheConditionReadsTheCallersIdentifierNotTheExternalIdentifierAlone`，帶標記 spec-example: edited-occurrence-addressing / The condition reads the caller's identifier, not the occurrence's external identifier alone（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）：呼叫者 `S`、場次識別碼 `S`、外部識別碼帶 `/RID=819223200`，回報為單獨修改過時拒絕，沒有回報時不拒絕；註解點名 `FloatingFollowingUpdateWiringTests` 與 `FloatingFollowingDeleteWiringTests` 的 pin。驗證：手動讓 `readsTwoWays` 用外部識別碼代替呼叫者的 id，第二個斷言變紅，還原。
- [x] 1.2 `Helpers/DocSections.swift`（章節：從一個標題整行到下一個 `## `；段落：以給定開頭的那一行，都要剛好一個）；`FloatingFollowingDeleteDocsTests` 與 `FloatingFollowingUpdateDocsTests` 新加的反向 pin 改用它；#550 gate 測試的註解照現在檢查的寫；#549 CHANGELOG 條目一次的正面 pin 與只看那個條目的反向 pin；#553 gate 最後一句的 pin（`DeletedOccurrenceTwoReadingsTests`）；#667 CHANGELOG 句子的 pin。驗證：在舊文字上變紅；每個限定範圍的反向 pin 把舊片語放回它的章節或段落各紅一次，還原。
- [x] 1.3 `ArchivedChangesDocsTests` 列出 `idd-667-floating-refusal-texts-low-findings`（兩條 requirement 由 `idd-667-fix1` 取代）與 `idd-667-fix1`（requirement「Span future refusals say what the identifier takes」與「A span future update through an occurrence whose recurrence ID reads two ways is refused」逐字比對主規格）。驗證：封存之後綠。

## 2. 改文字（綠）

- [x] 2.1 rules 檔：#550 那一節的前提與「識別碼或外部識別碼」；#553 gate 最後一句。驗證：1.2 的 gate pin 綠。
- [x] 2.2 [P] CHANGELOG：#667 條目的範圍句改成剛好說出限定了哪些。驗證：1.2 綠。
- [x] 2.3 [P] `DetachedOccurrenceSpan.swift` 的註解：要日期出自 PR #648 r3。只改註解。驗證：`git diff` 在 `Sources/` 底下只有註解行。
- [x] 2.4 [P] 封存的 `idd-667-floating-refusal-texts-low-findings/tasks.md` 加一則有日期的註記：2.4 的「No executable check」不成立，`ArchivedChangesDocsTests` 逐字比對那兩條 requirement（只增不改）。驗證：1.3 綠。

## 3. 檢查

- [x] 3.1 每個新的或改過的 pin 片語在它的檔案裡剛好一次；改到的測試類別、`ArchivedChangesDocsTests`；完整 `swift test` 一次；`origin/main` 上的測試沒有被刪，改名的列出來。
- [x] 3.2 封存（metadata 沒有地址，補回被丟掉的 trace 區塊），兩個 change 的 links 與 archived 檢查。
