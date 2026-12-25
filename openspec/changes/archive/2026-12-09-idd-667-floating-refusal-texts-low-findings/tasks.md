> Note (2026-12-24, #680): the note below says that `ArchivedChangesDocsTests` compares this change's two requirements with the canonical spec word for word. It does not: it checks that the heading of each of the two requirements of `idd-667-floating-refusal-texts-low-findings` occurs once in the canonical spec, skips the comparison of their bodies as superseded, and compares the canonical spec, word for word, with the delta of `idd-667-fix1`, which modifies both. The note's conclusion stands: the "No executable check" line of 2.4 does not hold. The entries below are as archived.

> Note (2026-12-09, #667 verify round 1): the entries describe the change as archived and are not rewritten. The "No executable check" line of 2.4 does not hold: `ArchivedChangesDocsTests` lists this change (and `idd-667-fix1`, which supersedes both of its requirements) and compares the archived requirements with the canonical spec word for word.

## 1. 測試先行（紅）

- [x] 1.1 [P] `FloatingFollowingUpdateTests` 新增 `testTheSecondPathReadsTheCallersIdentifier`，帶標記 spec-example: edited-occurrence-addressing / The second path reads the caller's identifier：選到的場次 id 是 `S/RID=819223200`、計時、沒有自己的時區，Mac 在 `Asia/Taipei`；呼叫者的 id 是 `S/RID=819223200` 而場次沒有回報為單獨修改過時拒絕，呼叫者的 id 是 `S` 而場次回報為單獨修改過時拒絕，`S` 而場次沒有回報為單獨修改過時不拒絕。（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）。驗證：手動把 `addressesOneOccurrence` 的 `identifier.contains(slotMarker)` 拿掉，第一個斷言變紅，還原。
- [x] 1.2 [P] `FloatingFollowingUpdateDocsTests.testTheReleaseGateSectionGivesTheOrderOfTheRefusal`（spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal）：正面句換成第二條路的兩種情形與「這個檢查的兩條路都走不到」；被換掉的片語只在 #550 那一節檢查，「改成一句：計時」只在 #532 那一節檢查。驗證：在舊文字上變紅。
- [x] 1.3 [P] `FloatingFollowingUpdateDocsTests`：zh README 更新段落的 pin 改成「例如時差是 0」；「(the same rule)」只在 #652 條目裡檢查。`FloatingFollowingDeleteDocsTests`：zh README 刪除段落的 pin 改成「例如時差是 0」，#549 gate 最後一句的 pin 改成場次時刻的時差；舊片語在各自的檔案裡不在。驗證：在舊文字上變紅。

## 2. 改文字（綠）

- [x] 2.1 rules 檔：#532 第 8 格、#549 gate 最後一句、#550 那一節（第二條路的兩種情形、第 6 步）。驗證：1.2、1.3 的 gate pin 綠。
- [x] 2.2 [P] `README_zh-TW.md` 兩段的「例如時差是 0」；CHANGELOG #652 條目「as at offset 0」、#549 條目「its `/RID=` digits」、新增 #667 條目。驗證：1.3 綠。
- [x] 2.3 [P] `EditedOccurrenceAddress.swift` 的註解改成例子，並寫出拒絕訊息不點名 `move_events_batch` 的理由；`DetachedOccurrenceSpan.swift` 的註解同樣寫出理由。只改註解。驗證：`git diff` 在 `Sources/` 底下只有註解行。
- [x] 2.4 [P] requirement「Span future refusals say what the identifier takes」的 #549 段落改稱「That passage」，由封存寫進主規格。No executable check: 改的是規格自己對那段文字的稱呼，沒有程式或文件讀它。

## 3. 檢查

- [x] 3.1 每個新的或改過的 pin 片語在它的檔案裡剛好一次；改到的測試類別、`ArchivedChangesDocsTests`、`ManifestParityTests` 通過；完整 `swift test` 一次；`origin/main` 上的測試沒有被刪。
- [x] 3.2 封存（metadata 沒有地址，補回被丟掉的 trace 區塊），links 與 archived 檢查。
