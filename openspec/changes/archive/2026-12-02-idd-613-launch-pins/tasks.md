## 1. LaunchedBinary 與它的 pin

- [x] 1.1 `testNoTestLaunchesAReleaseBinary` 的拒絕斷言原因，`extraEntries` 的檢查改用帶有變數位元組但不能執行的檔案（第 2、8 項）。驗證：拿掉 `extraEntries` 的 guard 時，以原因變紅，而且什麼都沒有啟動。
- [x] 1.2 `requireDebugImages` 用解析後的路徑判斷系統程式，`spawn` 一律讀它的 binary，註解收窄（第 1 項）。驗證：`/bin/..` 的路徑與 `spawn(/bin/sh)` 在未修的 helper 上變紅。
- [x] 1.3 釘 `let envp … = entries.map { strdup($0) } + [nil]`（第 3 項）。驗證：`envp` 改由別的陣列建出時變紅。
- [x] 1.4 去掉註解之後，deny 字面值在 Sources 裡只出現一次，而且在 `LiveStoreGuard` 的 `#if DEBUG` 內（第 9 項）。驗證：在另一個 Sources 檔多放一個時變紅。
- [x] 1.5 launch scan 的 pattern 提成 static，新增就地改 environment、`popen(`、`launchedProcess(`，並加寫法表（第 4 項）。驗證：拿掉任一個新增的寫法時變紅。

## 2. 其他 pin

- [x] 2.1 scenario 引用讀 `scenario`、`scenarios`、`as in`、`as` 四種寫法，非名稱的引號字串另外列出（第 5 項）。驗證：`as in` 的引用改成舊名稱時變紅。
- [x] 2.2 `[EKCalendar]?` 的預設值沿用 `noCalendars`，`noCalendars` 後面不能接字元（第 6 項）。驗證：拿回 `= nil` 的寫法時，`.none`、`Optional.none`、`[]` 這三列變紅。
- [x] 2.3 requirement「An all-day occurrence back at its slot is not counted as moved where both readings of its slot name one day」與 `UndoPostStateGuard.swift` 的註解改寫，加進 `AllDayOccurrenceSlotDocsTests`（第 7 項）。驗證：改回舊句時變紅。
- [x] 2.4 `CLAUDE.md` 與 #600 條目改指向 `LaunchedBinary.process`、`spawn` 與 `debugBuild`，並加 pin（第 10 項）。驗證：改回 `LaunchedBinary.environment` 時變紅。
- [x] 2.5 `AccessGateOrderDispatchTests` 的第 11 到 14 項。驗證：拿掉 `wasRecurring` true 的 fixture、`switch (operation) {`、在手寫清單外多一個 mirror case，各自變紅。

## 3. 文字與檢查

- [x] 3.1 CHANGELOG `[Unreleased]` 的 #600 與 #602 條目，以及 requirement「The driven tool and undo or redo entry points check access before they use the store」的 Not covered（兩個合成 batch）。
- [x] 3.2 三個時區的 suite、移除測試檢查、CI。
