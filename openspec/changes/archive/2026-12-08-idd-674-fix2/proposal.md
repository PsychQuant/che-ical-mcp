## Why

#674 第 2 輪 verify（issue comment 7510626602）留下 2 項 Blocking：寫入順序要求在行事曆的工作之前決定快照資料夾，但決定資料夾的事件要到那段工作中才確定；`raw/` 固定檔名讓同一來源的第二次讀取覆寫第一次的原文。同一區域另有四項：沒有事件的 run、沒有上一版的部分更正、行事曆寫入之後的部分寫入、撞名規則；以及短名淨化是黑名單、manifest 保留 URL 的 query。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：一次 run 分成解析、資料夾、寫入三段；沒有要寫的事件時不建快照；`skipped` 的寫入不帶路徑；取消在住宿資料夾加一筆讀取；寫入後的部分寫入怎麼記；`raw/` 每次讀取一個子資料夾；結構化檔是行事曆在 run 之後的樣子（部分更正與第一次讀取都適用）；名稱被任何檔案或資料夾佔用就加後綴；短名改白名單；URL 去掉 query。
- `plugin/skills/archive-event/SKILL.md` 的〈Source snapshots〉與 Procedure 指標照此改寫。

## Non-Goals

- 第 2 輪的列 5（網頁來源的 state 鍵）、列 10（一次 run 封存多個對象）、列 11（`stay.json` 進 git，牽涉使用者的決定 (c)）與 LOW 各列不在本輪。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 快照的寫入順序、每次讀取的原文、第一次讀取與部分更正、撞名、短名與 URL

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
