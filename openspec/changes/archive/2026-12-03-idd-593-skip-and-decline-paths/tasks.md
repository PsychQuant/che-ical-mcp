## 1. 測試與本體

- [x] 1.1 `EventModulesSkillDocsTests` 為三個新 Example 各加一個測試（requirement「The skill checks for a routing config before events are built」）；驗證：本體未改時 `swift test --filter EventModulesSkillDocsTests` 失敗
- [x] 1.2 `plugin/skills/event-modules/SKILL.md` section 2 補上三句：跳過唯一設定檔後停下來問、無法解析時請修正或問要不要繼續、拒絕加區塊時繼續並寫出日曆；驗證：1.1 的測試轉綠，每句刪掉後對應測試轉紅

## 2. 驗證

- [ ] 2.1 完整 `swift test` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都 0 失敗；`spectra validate` 與 `spectra analyze` 沒有 Critical 或 Warning；驗證：三個 log 與指令輸出
