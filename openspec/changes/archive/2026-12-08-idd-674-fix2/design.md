## Context

#674 第 2 輪 verify 的修正輪（idd-all 第二次 run）。計畫見 issue comment 7510677354。

## Goals / Non-Goals

**Goals**：快照資料夾在事件確定之後才決定；每次讀取的原文都留得住；沒有上一版時的結構化檔有定義。
**Non-Goals**：見 proposal。

## Decisions

1. **三段**：解析（所有問題答完）→ 資料夾與 `.gitignore` → 行事曆寫入與其餘檔案。`.gitignore` 仍在任何原文落地之前寫好並讀回（第 1 輪列 8 的保證不變）。
2. **`skipped`**：寫入回 `skipped` 時沒有寫 notes，所以沒有來源行會指錯；不另外搬資料夾。
3. **結構化檔取自行事曆**：不依賴上一版，部分更正與快照功能之前 archive 的會議都一樣處理。
4. **`raw/<序號>/`**：序號是 manifest 的 reading 順序，不取自來源。

## Risks / Trade-offs

- 新建的對象在寫入前就命名資料夾：寫入全部失敗時資料夾只剩 `.gitignore`；撞名規則把它算作已用，下一次會用 `-2`，報告會列出。
