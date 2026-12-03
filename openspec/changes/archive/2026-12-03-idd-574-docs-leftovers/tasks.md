## 1. 發布流程

- [x] 1.1 兩個 README 的第 1 到 3 步、區塊與祖先關係那一段；`build-mcpb.sh` 的提示。驗證：`ReleaseProcedureDocsTests` 在舊文字上變紅；區塊貼進互動式 `zsh -f` 對本機 bare repository 跑，乾淨時發布、build 途中出現同名 tag 時停在 push。

## 2. 場次與 undo 的文字

- [x] 2.1 `leftBehind` 改成過去式並寫出量過的形狀，所有表面與 pin。驗證：舊文字上變紅。
- [x] 2.2 被移到別天的場次與「指得到的只有」，所有表面與 pin（含舊句的反向 pin）。驗證：舊文字上變紅。
- [x] 2.3 `undo` 的新 ID、同一個 ID 的限制、move by copy 的 slot-held 子句，所有表面與 pin。驗證：舊文字上變紅。
- [x] 2.4 spec 的搜尋、回顯與重試規則；`matches()` 的註解。
- [x] 2.5 #538 gate 第 6、8 步。

## 3. 測試

- [x] 3.1 `/RID=` deny 讀保留字面值的本體。驗證：在 `dayReadings` 放一個 `"/RID="` 字面值時變紅。
- [x] 3.2 `.none` 的兩個註解。

## 4. 檢查

- [x] 4.1 三個時區的 suite、移除測試檢查、mutant。CI 在 PR 上跑。
