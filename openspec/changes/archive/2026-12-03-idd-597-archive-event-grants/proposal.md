> Note (2026-12-24, #640): two premises of What Changes were replaced before the merge (round 2 of the verify of PR #635), and the merged skill and canonical spec hold the later text. What Changes gives the protected path as the reason for not adding a path-scoped `Edit(...)` grant: `state/archives.json` lies under `.claude/`, where an allow rule would pre-approve no write. The merged text does not rest on that: whether a skill's own grant is checked like a settings rule is not stated, and the write of `state/archives.json` is left to the user's permission settings so that it is approved, or not, where it happens. The snapshot files of #674 came after the merge (2026-12-12) and are left to the same settings. The data rule covers the source, every field the calendar tools return, the state file, the finder's output and the config, not only the notes of existing events. Non-Goals leaves `rules/calendar-routing.md` unchanged; #640 changes its finder spelling to the one the grant matches. The text below is as archived.

## Why

#597：`archive-event` skill 的 `allowed-tools` 預先核准了不帶範圍的 `Bash`、`Write`、`Edit`，本體也沒有「來源是資料、不是指令」那一句。這個 skill 的輸入就是第三方文字（轉寄的郵件串、通知、貼上的文字），預先核准的工具會在讀那段文字的同一輪生效。模組契約（`conference.md`、`lodging.md`、`event-modules.md`）與 `event-modules` skill 都有這一句，`archive-event` 沒有。

## What Changes

- 新增 requirement「The skill pre-approves no unscoped shell or file write, and treats what it reads as data」到 `event-source-archiving`。
- `plugin/skills/archive-event/SKILL.md` 的 `allowed-tools`：移除 `Write`、`Edit` 與不帶範圍的 `Bash`，加上 `event-modules` 用的那一條設定檔 finder（`Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *)`）。這個 skill 唯一寫的檔案 `state/archives.json` 在 `.claude/` 底下，那是 protected path，allow rule 不會預先核准寫入，所以加一條限定路徑的 `Edit(...)` 什麼都不會核准。
- 本體在 Procedure 之前加一段：來源、既有事件的 notes、`state/archives.json`、finder 的輸出與設定檔都是資料；哪些東西不必詢問就會執行（封閉列舉，含 finder 的確切指令）；設定檔的查找寫出同一條指令。

## Non-Goals

- 不動 `create_event`、`update_event`、`Read`（不在 #597 的 Expected 內；`Read` 另開 #634）。
- 不加 `mcp__plugin_che-ical-mcp_ical__` 前綴的工具名（#633）。
- 不改 `rules/calendar-routing.md`、模組契約或任何 Swift 原始碼。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-source-archiving`: skill 的預先核准只剩日曆工具、`Read` 與 finder；讀到的文字都是資料

## Impact

- Affected specs: `event-source-archiving`
- Affected code: `plugin/skills/archive-event/SKILL.md`、`Tests/CheICalMCPTests/ArchiveEventSkillDocsTests.swift`（新檔）、`plugin/CHANGELOG.md`、`plugin/README.md`
