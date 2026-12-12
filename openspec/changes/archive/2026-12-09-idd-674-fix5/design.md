## Context

#674 fix4 verify 的修正輪；決定的依據是 issue comment 7519775678（使用者交給 Claude 決定）。

## Decisions

1. 讀取只寫進確定屬於這個來源的資料夾：身分待回答、`skipped` 交回別人的事件、會議沒有 umbrella 時都不留快照，寧可少一筆讀取，也不把讀取寫進錯的資料夾。
2. 從事件找回資料夾以 `event_id` 為準，不依賴來源行的識別，所以沒有識別的來源也找得到。

## Risks / Trade-offs

- 沒有 umbrella 的會議 run 不留快照；下一次有 umbrella 時再留。
