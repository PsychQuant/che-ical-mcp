> Note (2026-12-09, #663): entry 2.2 says that when the two `--cli` runs read differently, the run reports to #591 without holding the tag. Row 14 as merged is narrower: a differing pair whose row 11 answer is `skipped` falls in class (2) and holds the tag, and #663 points that sentence to the closed list instead of giving it a verdict of its own. These entries describe the change as archived on 2026-12-06 and are not rewritten.

## 1. Pins

- [x] 1.1 `ExclusionRetryGateDocsTests` 改掉引用三句被換掉的句子的 pin，並為第 13 列依規則分開的 `main` 回應、第 14 列的兩次讀取條件與 tag 封閉清單加 pin；改 rules 檔之前跑，新 pin 要是紅的。驗證：`swift test --filter ExclusionRetryGateDocsTests` 在 rules 檔改之前失敗。

## 2. Gate

- [x] 2.1 第 13 列：`65722b27` 的回應依比對到的事件有沒有自己的規則分開寫（沒有：衝突；有：`skipped`），兩者標成推得；系列 id 被讀成第二場的那條路上回 `skipped` 是 `main` 原本就有的缺陷，不是 PR #582 帶進來的；回 `skipped` 不打 tag 的規則不變。驗證：`ExclusionRetryGateDocsTests` 通過。
- [x] 2.2 第 14 列：第 11 列跟著回「沒有檢查」只在兩次 `--cli` 讀到相同的比對結果與系列物件時成立；兩次讀得不一樣時記下兩次的回應與各自重試之前那次 `list_events` 讀到的識別碼，回報到 #591，不擋 tag。驗證：`ExclusionRetryGateDocsTests` 通過。
- [x] 2.3 第 14 列：tag 規則改成封閉清單，涵蓋第 10、11 列四次重試的每一種回應（有寫入：擋；第 11 列 `skipped`：擋，回報到 #591 與 #544；第 10 列 `skipped`、第 11 列指名系列與第三場的衝突：預期；其他不寫入的回應：回報到 #591，不擋）。驗證：`ExclusionRetryGateDocsTests` 通過。

## 3. Checks

- [x] 3.1 每一個 pin 的句子在 rules 檔裡剛好出現一次（腳本數過）；讀 rules 檔的每一個 docs test class 都通過；沒有刪掉任何測試函式。驗證：`swift test --filter` 跑那些 class、`git diff` 檢查被刪的 `func test`。
