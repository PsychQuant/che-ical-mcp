## Why

#674 fix5 的 verify（issue comment 7540639103）沒有 Blocking，有 7 項 In-scope fix。其中三項是 fix5 新句子的範圍：身分待回答那一條會把已確定的組也排除、只寫成整個 run；`skipped` 那一條沒有說單一事件與會議場次怎麼處理，也沒有說報告；一項是 `.gitignore` 讀回只排除 `!raw` 開頭的行，`!/raw/`、`!*/`、`!**` 也會把 `raw/` 放回 git。另一項是 fix5 的三句沒有測試。

## What Changes

- 修改 requirement「The archived source is kept as a snapshot in the project folder」：身分待回答只排除那一個事件、組或住宿，已確定的組不因單一場次的問題而不留快照；`skipped` 依會議場次、住宿、單一事件分別處理，沒留的都寫進報告；`.gitignore` 讀回要求 `raw/` 之後沒有任何以 `!` 開頭的行。
- 新增兩個 Example：住宿的 `source`、`.gitignore` 讀回與待處理的取消；每一行來源行都以主旨結束。
- `plugin/skills/archive-event/SKILL.md` 照此改寫；測試照此改寫與新增。

## Non-Goals

- verify 列為 Follow-up 的項目（#8 到 #12）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: 快照的條件與 `.gitignore` 讀回

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSnapshotDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
