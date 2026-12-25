## Why

PR #627 第 4 輪 verify 在 `event-modules` skill 與其 spec 留下七個 LOW（#631）。其中四個的修法在 issue 裡已經寫定：無法解析的設定檔，使用者不繼續時怎麼辦、修好之後要重讀（item 1）；資料規則漏了模組開關、finder 的 stderr 與被跳過的檔案（item 3）；區塊無效時應該說「修正那個區塊」，不是再加一個（item 6）；finder 對某些候選檔靜默跳過，skill 的「有沒有跳過警告」分法因此誤判（item 7）。

## What Changes

- 修改 requirement「The skill checks for a routing config before events are built」（`event-modules-skill`）：跳過警告也包含 finder 用不了的候選檔；無法解析時使用者不繼續就不交給入口，修好後重讀；區塊無效時提議修正該區塊；資料規則加上 `conference_module`、`lodging_module`、finder 的 stderr，且不開啟被跳過的檔案；找到的設定檔關掉適用的模組時，交給入口前先說。新增四個 Example 與一個 Scenario。
- 修改 requirement「Config lookup walks up and the closest file wins」（`calendar-routing`）：finder 看到但用不了的候選檔（不是一般檔案的 `config.yaml`、目標不存在或到不了的 symlink、進不去的 `.ical` 或 `.claude`）也以警告略過；沒有候選檔時不出聲。
- `plugin/bin/find-ical-config.sh` 對這些候選檔印出警告；`plugin/rules/calendar-routing.md` 第 1 節補一句。

## Non-Goals

- item 2（接受設定檔提議之後的下一步，含新檔放專案層或使用者層）、item 4（封存 change 的 task 2.1）、item 5（較遠的檔案收到 routing 區塊）都還有未決的選擇，本 change 不處理。INFO 各列也不處理。
- 不改 `--quotas` 模式、不改任何 Swift 原始碼。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `event-modules-skill`: 跳過警告的範圍、無法解析與區塊無效的下一步、資料規則
- `calendar-routing`: finder 用不了的候選檔也以警告略過

## Impact

- Affected specs: `event-modules-skill`、`calendar-routing`
- Affected code: `plugin/skills/event-modules/SKILL.md`、`plugin/bin/find-ical-config.sh`、`plugin/bin/tests/find-ical-config.test.sh`、`plugin/rules/calendar-routing.md`、`Tests/CheICalMCPTests/EventModulesSkillDocsTests.swift`、`Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift`
