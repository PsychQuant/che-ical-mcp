## Context

#674 第 1 輪 verify 的修正輪。修法與取捨寫在 issue 的 Implementation Plan (fix round 1)（comment 7509873741）與 Choice Default Record（comment 7509880208）。

## Goals / Non-Goals

**Goals**：快照對應不再依賴來源識別；寫入順序與路徑限制明確；部分更正與既有事件不產生錯的比對或與 conference §6 衝突。

**Non-Goals**：不改模組契約；#675 追蹤的四件事。

## Decisions

1. **以事件為準**：資料夾屬於 §2 或模組在這次 run 解析出的事件、議程組（umbrella）或住宿，manifest 記 `event_id`。模組已經判斷過「是不是同一場會議、同一筆住宿」，快照沿用那個判斷，不另立一套來源比對。每次讀取的來源識別仍記在 `readings[].source`，供人查證。
2. **三步尋找**：state 的 `snapshot`（manifest 的 `event_id` 相符才算）→ base 底下 manifest 相符的資料夾 → 新資料夾。
3. **順序**：`.gitignore` 先寫並讀回才做其他事，避免原文在沒有 ignore 的狀態下落地；行事曆的工作在中間，因為新事件的 `event_id` 要建完才知道。
4. **來源行**：只寫在新建的事件上，既有事件不動；既有場次要有路徑需改 conference 契約（#675）。

## Risks / Trade-offs

- 先寫 `.gitignore`、後寫 manifest：中間建事件失敗時，資料夾只有 `.gitignore`，下一次 archive 找不到它（沒有 manifest），會另開一個。報告會列出 pending，影響只是多一個空資料夾。
