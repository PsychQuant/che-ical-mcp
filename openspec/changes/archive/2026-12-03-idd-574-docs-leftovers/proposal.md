## Why

PR #562 的 verify 留下一批文字與測試的尾巴（#574）：發布流程讀 tag 之後照樣往下走、沒有綁定 repository、貼進沒開 `interactivecomments` 的 zsh 會失去檢查；#549 的 `leftBehind` 用現在式說兩個量過的形狀；被移到別天的場次被說成「找不到」，程式其實回答那一天開始的東西；`undo` 說明把 iCloud 給的新 ID 寫成 undo 的動作；move by copy 的「時段被佔住」沒有說是 split move；同一個 ID 的限制沒有說 create 的 undo 要先通過檢查；#538 gate 第 6、8 步的說明；`dayReadings` 的 `/RID=` deny 讀的是字面值被抹掉的程式碼；兩個測試註解少了 `.none` 的條件。

## What Changes

- 發布流程（兩個 README、`scripts/build-mcpb.sh` 的提示）：新的 clone、git 打 tag、不強制 push、對寫明的 repository 用完全相同的 ref 名稱讀回、commit 不是 build SHA 就停、`gh release create --repo … --verify-tag`、發布後再讀一次；整段在一個 `set -eu`、`pipefail` 的 subshell 裡，沒有註解。第 1 步的檔案、`[Unreleased]` 的規則、祖先關係那一段。
- `EditedOccurrenceAddress.leftBehind`（執行期文字）改成過去式、寫出量過的兩個形狀、往前移的沒有跑；`delete_event` 說明、README、CHANGELOG、spec、gate 第 8 格同步。
- 被移到別天的場次：`update_event`、`delete_event`、`move_events_batch` 的說明與 manifest 摘要、README、CHANGELOG、spec 改成「那一天指不到它，回答的是那一天開始的東西」；「指得到的只有」那一句綁到仍以系列 ID 指的場次。
- `undo`：新的 ID 是 store 給的（iCloud 量過）；同一個 ID 的限制加上 create 的 undo 通過檢查（#236）；move by copy 的 slot-held 子句改成 split move、還原成功之後才查副本。
- spec `edited-occurrence-addressing` 的搜尋、回顯與重試規則不再重疊；`matches()` 的註解只說量過的來源。
- `.claude/rules/mcp-binary-version-testing.md` 的 #538 gate 第 6、8 步（#559 的 G38、G23）。
- 測試：`/RID=` deny 改讀保留字面值的函式本體；`.none` 的兩個註解加上沒有獨立事件的條件；新的 `ReleaseProcedureDocsTests`。README 的區塊另外用手貼進互動式 zsh、對本機 bare repository 跑過；測試裡不跑，因為測試只能經 `LaunchedBinary` 啟動 process（`LiveStoreGuardTests`）。

## Non-Goals

- 不改任何寫入、刪除或 undo 的行為；只有一句拒絕文字（`leftBehind`）的字。
- 不寫強制執行的發布 script（另開 issue）；不設 tag protection。
- v1.23.0 的 README 摘要列（D3）維持與 tag 相同。
- #559 第 4 節（待維護者決定的行為）與第 6 節的裝置執行（G1、Google 鬧鐘格）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `edited-occurrence-addressing`: 被移到別天的場次、#549 的已知缺陷、搜尋與重試的文字。
- `undo-history-discard`: move by copy 的 slot-held 子句與同一個 ID 的限制。

## Impact

- Affected specs: `edited-occurrence-addressing`, `undo-history-discard`
- Affected code: `Sources/CheICalMCP/Server.swift`（說明文字）、`EventKit/EditedOccurrenceAddress.swift`（一句執行期文字與註解）、`EventKit/MoveByCopyUndo.swift`、`EventKit/UndoManager.swift`、`EventKit/DetachedOccurrenceSpan.swift`（註解）、`mcpb/manifest.json`、`README.md`、`README_zh-TW.md`、`CHANGELOG.md`（`[Unreleased]`）、`scripts/build-mcpb.sh`、`.claude/rules/mcp-binary-version-testing.md`、測試。
