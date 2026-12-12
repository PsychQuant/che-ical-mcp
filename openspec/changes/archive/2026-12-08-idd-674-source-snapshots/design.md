## Context

使用者在 #674 的 Decision comment 定下四點：快照本體放專案資料夾、`.claude/.ical/` 只記指標；資料夾名 `YYYY-MM-DD_<短名>`，比對只用 manifest 的完整來源識別，撞名加 `-2`；原文放 `raw/`、預設不進 git；範圍涵蓋會議模組、單一事件、住宿模組。

`plugin/rules/event-modules.md` 規定：持有 state 的入口（`archive-event`）在自己的 spec 記錄模組如何改變那份 state。快照與 `state/archives.json` 同性質，所以契約歸 `archive-event` 與 `event-source-archiving`，不放進「所有模組共用」：`/quick-event` 與 `calendar-management` 也會跑模組，但它們不持有 state，也不寫快照。

## Goals / Non-Goals

**Goals**

- 每次 archive 都留下「讀到的原文」與「建事件用的結構化資料」，位置由 config 決定、可預測。
- 同一來源再讀一次時找得到上一份，報告列出兩版的差異。
- 原文不進 git；結構化檔不含模組會遮罩或排除的祕密。

**Non-Goals**

- 不讓新舊快照的比對影響 dedup：快照檔是任何人都能改的資料，與事件 notes 一樣，不能拿來做決定。會議 §6 與住宿 §4 的判斷維持原樣。
- 不讓使用者關掉 raw 保存（不在 issue 與四點決定內）。
- 不回填舊的 `archives.json` entry，也不搬使用者既有的手動快照。
- 不改 itinerary Stop hook：快照寫在專案資料夾，hook 可能在該 session 提醒一次；使用者可在 `itinerary_ignore` 列出快照資料夾。
- 不改住宿事件的 notes：住宿模組逐行規定 notes，`Source:` 行的結尾有固定格式（`changed by the user on …`），快照指標只記在 `archives.json`。

## Decisions

1. **位置**：config key `source_snapshots`，值是相對於工作目錄的路徑（與 `state/archives.json` 同一個基準，config 來自上層目錄時也一樣）；沒設時是 `sources`。絕對路徑、含 `..`、或解析後（跟隨 symbolic link）落在工作目錄之外的值：報告、不寫。替代方案「放 `.claude/.ical/sources/`」被使用者否決。
2. **資料夾名**：日期取會議第一天、入住日或單一事件的開始日；短名取會議短名、住宿名稱或事件標題。`/`、`\`、`:` 與控制字元換成 `-`，去掉開頭的 `.` 與空白，截到 40 字元，什麼都不剩時用 `source`。短名來自不可信的文字，所以要淨化並限制在工作目錄內。
3. **比對只看 manifest**：資料夾屬於哪個來源，只由 `_manifest.json` 的 `source` 決定，不從資料夾名反推。`source` 是 §2 用的識別：原始通知的 Message-ID、網頁 URL；住宿是 `lodging:<reservation number>`（同一筆訂房的確認、變更、取消信都歸同一份快照）。名稱被別的來源佔用時才加 `-2`、`-3`。
4. **再讀一次**：同一資料夾，`readings` 加一筆；舊的結構化檔改名帶上它那次讀取的時間，新的用原名。報告列出差異，只報告。
5. **檔案**：`_manifest.json`（`source`、`readings`：每筆 `read_at`（帶 offset）、`via`（`mail`／`web page`／`pdf`／`pasted text`）、`assembled`、`raw`、`structured`）；`raw/`；只有一行 `raw/` 的 `.gitignore`（不依賴所在 repo 的設定；不在 git repo 裡時無作用）；結構化檔：會議 `program.json`＋`program.md`、住宿 `stay.json`、單一事件 `event.json`。
6. **隱私**：結構化檔與 manifest 不含會議模組遮罩的值（conference §4）與住宿 secrets 規則列的種類（lodging §3）；`raw/` 是原文，含祕密，不進 git，但讀得到專案資料夾的人讀得到它，第一次建資料夾時報告說明。
7. **寫不了時**：使用者的權限設定拒絕、沒人能核准、或路徑被拒：行事曆的工作照常，報告列為 pending，entry 不寫 `snapshot`。
8. **來源行**：單一事件與會議事件的來源行結尾加 ` · 快照：<相對路徑>`；路徑對同一來源固定，再讀一次不會讓 notes 變動。

## Risks / Trade-offs

- `raw/` 在 Dropbox 等共用資料夾裡仍可被讀 → 報告說明；不進 git 只擋 remote。
- 既有會議事件在下一次 re-paste 時來源行多了快照路徑，報告會列為 notes 有改寫 → 一次性的，之後路徑固定。
- 快照寫入會讓 itinerary 提醒在該 session 出現一次 → 文件說明可用 `itinerary_ignore`。
