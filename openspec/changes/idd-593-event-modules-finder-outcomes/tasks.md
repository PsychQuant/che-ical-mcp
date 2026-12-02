## 1. 先寫測試（RED）

- [ ] 1.1 `EventModulesSkillDocsTests` 依新的 Example 改寫或新增測試，每個測試帶 `spec-example: event-modules-skill / <Example 標題>`：中文觸發詞、契約定義建出什麼、exit 1 無警告、found config 的區塊提議、無法解析的 YAML、跳過後 exit 0 的停下來問、同意後照 found config 處理、跳過後 exit 1 不提議新檔、其他 exit status、整句資料規則；驗證：`swift test --filter EventModulesSkillDocsTests` 在本體與文件未改前失敗
- [ ] 1.2 加一個不綁 Example 的收斂測試：`plugin/CLAUDE.md`、`plugin/README.md`（兩處）、`plugin/CHANGELOG.md` 的 `event-modules` 條目不逐項重述 finder 的 exit status，改指向 skill 的 section 2；驗證：同一指令此時失敗

## 2. skill 本體與文件（GREEN）

- [ ] 2.1 `plugin/skills/event-modules/SKILL.md` 的 description 加入 `會議`、`研討會`、`學會大會`、`把議程加進行事曆`，本體開頭的資料句把 finder 的輸出與設定檔列為資料並只用兩個欄位，並加一句「模組建出什麼由契約定義」（requirement「The plugin ships a trigger skill for the event modules」與「The skill points to the module contracts and restates none of them」）；驗證：任務 1.1 中對應的測試轉綠
- [ ] 2.2 本體 section 2 改寫成五種互斥的 finder 結果加上一組「Using a found config」規則（讀不到、無法解析、有效區塊、沒有或無效區塊），跳過後同意用較遠的檔也走這組規則，跳過後 exit 1 不提議任何新設定檔（requirement「The skill checks for a routing config before events are built」）；驗證：任務 1.1 其餘測試轉綠
- [ ] [P] 2.3 `plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md` 的 `event-modules` 條目改成不逐項重述、指向 section 2；驗證：任務 1.2 的測試轉綠，`testThePluginDocumentsNameTheSkill` 仍通過

## 3. 驗證

- [ ] 3.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；驗證：三個 log 的結尾
- [ ] 3.2 每個新句子或改寫句子刪掉後對應測試轉紅（mutation）；驗證：mutation 表
- [ ] 3.3 `spectra validate idd-593-event-modules-finder-outcomes` 與 `spectra analyze` 沒有 Critical 或 Warning；驗證：指令輸出
