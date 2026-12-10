> Note (2026-12-10, #663, decision (F), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7574910741): two rules written into this branch after verify rounds 5 and 6 were taken out of the change again: that every `create_calendar` of row 14 must answer `created` (with a `skipped` calendar neither used nor deleted), and the rewrite of the #544 section's closing check that followed from it. The closing sentence and row 14's calendar sentences are as they were before those rounds; keeping a run from using or deleting a calendar it did not create is tracked in #687. The text below is as archived.

> Note (2026-12-10, #663, decision (E), https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7573194690): this note supersedes the pass condition given in the note below it (five occurrences and none in week five), which decision (E) changed later the same day. Besides five occurrences and none in week five the read-back now requires one occurrence in each of weeks one, two, three, four and six, the setup's `update_event` (span `this`, the first occurrence's `notes`) to have answered `updated`, and the read-back (`list_events` with `detail_level` `"standard"`) to show the edited `notes` on the occurrence of week one and on no other; a mismatch on any of these is redone once like a count mismatch, and a second one holds the tag. The identifier shapes stay out of the pass condition. The text below is as archived.

> Note (2026-12-10, #663): two claims written in the notes and text of #663 were replaced after this archive. The 「only two forms」 claim (that, by the code, a row 10 `skipped` with another `id` has only two forms) was not complete: a match that is another series' first occurrence edited in place answers with that series' identifier, so commit 0f25d98c gives the forms as examples. The reason that such an answer breaks #544's contract did not hold: none of the forms breaks what the #544 changelog entry promises. The maintainer's decisions of 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7571600431 and https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7572297809) give the ground now in the rules text: `skipped` is a success answer, and one whose `id` is not the identifier the read-back's four unedited occurrences share (or with any `id` when they share none) holds the tag, as before reported to #544 and #591. By the same decisions the identifier shapes left the read-back's pass condition, which is now five occurrences and none in week five; a different shape is recorded and rows 10 and 11 are run all the same. The text below is as archived.

> Note (2026-12-09, #663): the read-back paragraph merged after this archive also says where the first mismatch is recorded (with the zone's later result, in the report to #591), that the redo calendar's name still contains `#544`, and what a second mismatch records; and the section's "每個時區各用一個新的…拋棄式日曆" sentence notes the redo calendar. These entries are not rewritten.

## 1. Pins

- [x] 1.1 `ExclusionRetryGateDocsTests` 為每一句改過的句子改 pin（一節開頭的重試次數、第 14 列的讀回、日期寫法、識別碼的規則、第二類、第四類、tag 清單的引言），被換掉的片語加反向 pin；改 rules 檔之前跑，新 pin 與反向 pin 要是紅的。驗證：`swift test --filter ExclusionRetryGateDocsTests` 在 rules 檔改之前失敗。

## 2. Gate

- [x] 2.1 第 14 列第二類加入第 10 列 `id` 不是系列識別碼的 `skipped`（理由是 #544 的契約，寫出這條路上的兩種形式，不歸給 #578）與兩次都不符的讀回，都擋 tag；第四類只剩其餘不寫入的錯誤；每一種回應只屬於一類。驗證：`ExclusionRetryGateDocsTests` 通過，並逐一對照第 10、11 列每一種回應與讀回結果落在哪一類。
- [x] 2.2 第 14 列的讀回寫明 `list_events` 的日曆與日期時間範圍、一個通過條件（含第一場的 `/RID=` id），不符時在新名稱的日曆重做一次，再不符歸第二類；一節開頭與設定句改成「至多四次」；識別碼在公開回報裡只寫形狀；日期寫法涵蓋 `occurrence_date`。驗證：`ExclusionRetryGateDocsTests` 通過。
- [x] 2.3 封存的 `idd-663-544-release-gate-row-14-reasons-and-prem` 的 `proposal.md` 與 `tasks.md` 頂端各加一行 `> Note (2026-12-09, #663): …`，條目本身不改。驗證：`git diff` 只在兩個檔案的開頭各多一行註記與一個空行。

## 3. Checks

- [x] 3.1 每一個 pin 的句子在 rules 檔裡剛好出現一次（腳本數過）；讀 rules 檔或 `openspec/changes` 的每一個 docs test class 都通過；全套件在最後的 head 跑一次；沒有刪掉任何測試函式。驗證：`swift test --filter` 跑那些 class、`swift test`、`git diff origin/main` 檢查被刪的 `func test`。
