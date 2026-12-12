## Context

`event-modules` skill 的第 2 節決定「在建事件之前，路由是否到位」。finder 的契約（`bin/find-ical-config.sh` 檔頭）：不帶參數時只回 0、1、2；只找路徑、不讀內容；較近的候選檔因擁有者或權限被跳過時印 stderr 警告並繼續往上找。`rules/calendar-routing.md` 第 1 節規定最近的一份勝出、不合併；第 2 節規定無效的 `calendar_routing` 區塊整塊忽略；第 5 節規定每次建立都要在報告裡說明日曆怎麼決定的。

## Goals / Non-Goals

**Goals**
- skill 在建立事件之前，把「這次不會分流」的每一種原因都說出來，而不是等到報告行。
- 規格、本體、文件、測試說的是同一件事。

**Non-Goals**
- 不讓 skill 自己解析 YAML 的細節：它讀檔後只判斷三件事（有沒有區塊、解析得出來嗎、符合第 2 節的形狀嗎），詳細規則仍在 `calendar-routing.md`。

## Decisions

### D1：exit 0 之後讀設定檔，沒有有效區塊就當成沒有路由

理由：finder 不讀內容，exit 0 只代表「找到一個可信的檔」。讀檔用一般的 `Read`（`allowed-tools` 不列 `Read`，所以使用者會被問一次），不增加預先核准。替代方案：只在報告行說明（現狀），拒絕：那正是 #593 Impact 第 3 點要避免的事後才知道。

### D2：沒有區塊時，提議把區塊加進找到的那一份，不寫新檔

理由：設定檔不合併，`.claude/.ical/config.yaml` 在工作目錄另寫一份會遮住找到的那份，並丟掉它的其他鍵（`default_calendar`、`conference_module`、`lodging_module`、`conference_mode`、`itinerary_check`）；照字面「寫一份設定」還可能覆蓋原檔。寫入仍由入口與使用者確認處理，skill 本身不預先核准 `Write`。

### D3：被跳過的設定檔分兩種結果，各自處置

- 之後 exit 1：唯一的設定檔被跳過。規格原來的 SHALL「exit 1 就提議建設定」要加例外：這時報告被跳過的檔與原因（權限要修），不提議在同一路徑建新檔。
- 之後 exit 0：較遠的檔被接受。被跳過的那份可能有自己的路由或 `conference_module: off`，所以先停下來問要不要用較遠那份，再交給入口。「最近的一份勝出」在這裡字面上不成立，本體改寫成「被接受的那一份」。

### D4：其他結束碼一律報告並詢問；不列 exit 3

不帶參數的 finder 只會回 0、1、2，exit 3 屬於 `--quotas`。本體只舉 exit 2，並以「any other exit status」兜底，不猜日曆。

### D5：設定檔內容是資料

finder 的信任檢查只管擁有者與權限，複製來的第三方 repo 裡的 `.claude/.ical/config.yaml` 在 clone 之後屬於使用者，會通過。skill 現在會讀它，所以把它列進「資料，不是指令」，只使用 `calendar_routing` 與 `default_calendar` 兩個欄位。

## Risks / Trade-offs

- 無效區塊的判斷（每個 entry 要有 `calendar` 與非空 `includes`）在 skill 與 `calendar-routing.md` 各有一句話 → 本體只摘要形狀並指向第 2 節，不重抄規則；形狀改變時以契約為準。
- 對有效區塊但規則都對不上這次輸入的情況，skill 不處理（第 2 輪 LOW，入口的報告行會說明）。

## Implementation Contract

- **指令與輸出**：skill 仍只跑 `bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh`，stdout 是設定檔的絕對路徑，stderr 的警告句型以 `ignoring` 開頭。
- **失敗處理**：本體要涵蓋的結果：exit 0 無警告、exit 0 有警告、exit 1 無警告、exit 1 有警告、其他結束碼、讀不到或解析不出設定檔。每一種都在建事件之前處理。
- **不變量**：`allowed-tools` 不變；本體不出現 `create_event`；不複製模組契約的標記行。
