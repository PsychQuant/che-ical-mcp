> Note (2026-12-10, #663): two claims written in the notes and text of #663 were replaced after this archive. The 「only two forms」 claim (that, by the code, a row 10 `skipped` with another `id` has only two forms) was not complete: a match that is another series' first occurrence edited in place answers with that series' identifier, so commit 0f25d98c gives the forms as examples. The reason that such an answer breaks #544's contract did not hold: none of the forms breaks what the #544 changelog entry promises. The maintainer's decisions of 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7571600431 and https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7572297809) give the ground now in the rules text: `skipped` is a success answer, and one whose `id` is not the identifier the read-back's four unedited occurrences share (or with any `id` when they share none) holds the tag, as before reported to #544 and #591. By the same decisions the identifier shapes left the read-back's pass condition, which is now five occurrences and none in week five; a different shape is recorded and rows 10 and 11 are run all the same. The text below is as archived.

> Note (2026-12-09, #663): the rules text merged with this change is wider and was re-decided. After the archive, the read-back failure was widened to any reading other than five occurrences without the fifth week, and verify round 1 led the maintainer to decide on 2026-12-09 (https://github.com/PsychQuant/che-ical-mcp/issues/663#issuecomment-7547232323) that a row 10 `skipped` whose `id` is not the series' identifier holds the tag and is reported to #544 and #591 (it breaks #544's contract; it is not an answer #578 removed), and that a zone whose read-back fails is redone once on a new calendar, a second failure holding the tag. Change `idd-663-fix1` records that text. These entries describe the change as archived and are not rewritten.

## 1. Pins

- [x] 1.1 `ExclusionRetryGateDocsTests` 改掉引用被換掉的句子的 pin（第 13 列最後一句、第 14 列兩次讀取的條件句與那一句、tag 清單的引言、第四類），為新句子加 pin（第 10 列之前的讀回、第四類的三個成員與各自的理由、`main` 在 +08:00 量過、以標題與開始時間找重複事件的那次查詢、第 11 列的排除順序），並為被換掉的片語加反向 pin；改 rules 檔之前跑，新 pin 與反向 pin 要是紅的。驗證：`swift test --filter ExclusionRetryGateDocsTests` 在 rules 檔改之前失敗。

## 2. Gate

- [x] 2.1 第 14 列：第 10 列重試之前那次 `list_events` 要讀到五個場次、沒有第五週的場次；讀到第五週的場次時，那個時區不做第 10、11 列，照第四類處理。第四類改成「其他結果」，每個成員各自寫出理由：讀回讀到第五週的場次；第 10 列 `id` 不是系列識別碼的 `skipped`（只寫識別碼的形狀，另外回報到 #578）；其餘不寫入的錯誤（最多多回一次錯誤）；都不擋 tag。驗證：`ExclusionRetryGateDocsTests` 通過，並逐一對照第四類的每個成員與它的理由。
- [x] 2.2 第 14 列：兩次讀取不一樣的那一句改指向下面的分類，不自帶 tag 判定；同樣讀取的條件句同時寫出「第 10 列回沒有檢查」與「兩次讀到相同」；「重複的查詢」改成「以標題與開始時間找重複事件的那次查詢」；第四類括號寫明 `main` 的衝突在 +08:00 量過（PR #582 的裝置表），UTC 與 America/Los_Angeles 是推得。驗證：`ExclusionRetryGateDocsTests` 通過。
- [x] 2.3 第 11 列寫明排除日照「第五場、第三場」的順序與理由；第 13 列最後一句刪掉「因此」，tag 規則不變。驗證：`ExclusionRetryGateDocsTests` 通過。
- [x] 2.4 封存的 `idd-656-544-release-gate-rows-13-and-14` 的 `proposal.md` 與 `tasks.md` 頂端各加一行 `> Note (2026-12-09, #663): …`，說明第 14 列對第 11 列回 `skipped` 的兩次讀取仍擋 tag、下面的條目照封存時的原文；條目本身不改。驗證：`git diff` 只在兩個檔案的開頭各多一行註記與一個空行。

## 3. Checks

- [x] 3.1 每一個 pin 的句子在 rules 檔裡剛好出現一次（腳本數過）；讀 rules 檔或 `openspec/changes` 的每一個 docs test class 都通過；全套件在最後的 head 跑一次；沒有刪掉任何測試函式。驗證：`swift test --filter` 跑那些 class、`swift test`、`git diff origin/main` 檢查被刪的 `func test`。
