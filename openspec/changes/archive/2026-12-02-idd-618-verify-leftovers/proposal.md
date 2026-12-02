## Why

PR #614、#615 與 #617 的 verify 留下 13 項 LOW 與 INFO（#618）。每一項都是測試 pin、測試的位置或文字，檢查的或說的跟程式做的不完全一樣：launch scan 漏了幾種就地改 environment 的寫法，`extraEntries` 的檢查會因為找不到 debug binary 而被略過，`CLAUDE.md` 說的「一定讀 server image」比程式寬，deny 字面值只掃 `Sources/CheICalMCP` 的 `.swift`，README 沒提 `similar_events_errors`，#585 的成本說明與開頭那句少了條件。

## What Changes

- `LiveStoreGuardTests`：
  - launch scan 新增：複合指派、下標後的 `?`／`!`、鍵裡有中括號、下標值上的字串修改方法、`remove(at:)` 等 `remove…` 方法、`&…environment` 的 inout。每一種寫法一列，只有它抓得到；`!= nil` 與 `]!="1"` 是不抓的列。
  - `updateValue` 一列。
  - `carries` 那段移到 `debugBuild()` 之前。
  - deny 字面值改數 `Sources/` 底下每一個檔案。
  - 新增 pin：`CLAUDE.md` 的 `running:` 那句。
- 文字：
  - `CLAUDE.md` 的 `LaunchedBinary` 那一句。
  - 兩個 README 的 #590 段落加一句 `similar_events_errors`。
  - `Server.swift` 的 `SimilarSearch` 註解（不要合成 `Hashable`；沒有名字只有 test double 做得出來）。
  - CHANGELOG `[Unreleased]` #585 條目的開頭與成本說明，`CreateRetryMovedFirst.swift` 的註解。
  - 封存的 #585 proposal 那一句（archive-first 解鎖只開在那一次寫入的期間）。

## Non-Goals

- 不改 production 的行為。Sources 只改註解。
- 不改 batch-similar-events spec 的「read without a name」（test double 做得出這個狀態，spec 也涵蓋它）。
- 不把測試改成 Swift Testing。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: (none)
- Affected code:
  - 測試：
    - `Tests/CheICalMCPTests/LiveStoreGuardTests.swift`
    - `Tests/CheICalMCPTests/CreateRetryMovedFirstOccurrenceDocsTests.swift`
    - `Tests/CheICalMCPTests/SimilarEventsErrorsDocsTests.swift`
  - 文字：
    - `Sources/CheICalMCP/Server.swift`（只改註解）
    - `Sources/CheICalMCP/EventKit/CreateRetryMovedFirst.swift`（只改註解）
    - `CLAUDE.md`、`README.md`、`README_zh-TW.md`、`CHANGELOG.md`
    - `openspec/changes/archive/2026-12-02-idd-585-moved-first-occurrence-retry/proposal.md`
