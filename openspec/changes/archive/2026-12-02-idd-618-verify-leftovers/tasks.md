## 1. LiveStoreGuardTests 與 CLAUDE.md

- [x] 1.1 launch scan 的新寫法與 `updateValue` 一列，不抓的列加 `!= nil` 與 `]!="1"`（第 1、2 項）。驗證：舊 pattern 上新列變紅；拿掉每一個新增的部分，只有它的那一列變紅。
- [x] 1.2 `carries` 移到 `debugBuild()` 之前（第 3 項）。驗證：只是位置，suite 一定會 build 出 binary，所以看不到紅；讀 diff 確認。
- [x] 1.3 `CLAUDE.md` 那一句改寫並 pin 一次，舊的括號句不在（第 4 項）。驗證：舊文字上變紅。
- [x] 1.4 deny 字面值數 `Sources/` 底下每個檔案（第 5 項）。驗證：在 `.m` 放一個名字時變紅。

## 2. similar_events_errors

- [x] 2.1 兩個 README 的 #590 段落各加一句，pin 一次（第 6 項）。驗證：舊 README 上變紅。
- [x] 2.2 `SimilarSearch` 註解：不要合成 `Hashable`；沒有名字的狀態只有 test double 做得出來（第 7、8 項）。

## 3. #585 文字

- [x] 3.1 成本說明照程式改寫（`secondSlot` 有答案時、請求的種類、規則也要有、系列物件讀兩次、不拒絕的建立答案才相同），pin 改寫（第 9 到 12 項）。驗證：舊句上變紅。
- [x] 3.2 CHANGELOG 開頭與 `CreateRetryMovedFirst.swift` 註解加上 30 秒的條件（第 13 項）。驗證：舊開頭句上變紅。封存的 #585 proposal 經 archive-first 解鎖改一句，解鎖只開在那一次寫入的期間（解鎖是整台機器的旗標檔）。

## 4. 檢查

- [x] 4.1 三個時區的 suite、移除測試檢查（沒有移除）、mutant（16 個都變紅）。CI 在 PR 上跑。
