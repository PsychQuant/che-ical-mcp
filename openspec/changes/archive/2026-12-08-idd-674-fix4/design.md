## Context

使用者把收窄的決定交給 Claude（issue comment 7519775678）。

## Goals / Non-Goals

**Goals**：消除「路徑先寫進 notes」與「沒寫入就不留版本」兩個根源。
**Non-Goals**：見 proposal。

## Decisions

1. **來源行不帶路徑**：路徑寫進 notes 就必須在建資料夾前決定，而 skill 不改寫既有 notes，任何失敗都變成永久錯誤。指標改只放 state 與 manifest；來源行的 Message-ID 或 URL 是 manifest 讀取的 `source`，仍可從事件找回資料夾。也解除與 conference §6 的衝突，Choice Default Record 隨之失效。
2. **找到既有事件就留讀取**：「當初依據哪一版」的問題與使用者是否接受變更無關。`applied` 讓比對看得出這一版有沒有反映到行事曆。

## Risks / Trade-offs

- 從行事曆看不到快照位置，要經 state 或 manifest 反查；報告每次都列出資料夾。
