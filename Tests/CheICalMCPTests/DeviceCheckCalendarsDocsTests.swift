import XCTest

/// #687: the release gates create throwaway calendars and lists by name and delete them at the end. One closed rule
/// says which ones a run may write into and delete, and how its closing count is read; every gate section follows it.
/// A sentence of these passages turned into its opposite is a different instruction, so they are compared whole (#683).
final class DeviceCheckCalendarsDocsTests: XCTestCase {
    private static let heading = "## 裝置檢查的拋棄式日曆與清單：只寫、只刪這一次建立的（#687）"

    private func rules() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(".claude/rules/mcp-binary-version-testing.md"), encoding: .utf8)
    }

    private func section(_ heading: String, in text: String) throws -> String {
        let start = try XCTUnwrap(text.range(of: heading), heading)
        let end = text.range(of: "\n## ", range: start.upperBound..<text.endIndex)?.lowerBound ?? text.endIndex
        return String(text[start.lowerBound..<end])
    }

    private func assertOnce(_ passage: String, in text: String, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: passage).count - 1, 1, text, line: line)
    }

    // spec-example: device-check-calendars / the rule stands once, before the gates
    func testTheRuleStandsOnceBeforeTheGates() throws {
        let text = try rules()
        XCTAssertEqual(text.components(separatedBy: Self.heading).count, 2)
        let rule = try XCTUnwrap(text.range(of: Self.heading)), gate = try XCTUnwrap(text.range(of: "\n## Release gate"))
        XCTAssertLessThan(rule.lowerBound, gate.lowerBound)
        XCTAssertEqual(try section(Self.heading, in: text), Self.rule)
    }

    // spec-example: device-check-calendars / what the closing count finds
    func testWhatTheClosingCountFinds() throws {
        let count = try XCTUnwrap(Self.rule.range(of: "4. **查核**")), list = String(Self.rule[count.lowerBound...])
        let classes = list.components(separatedBy: "\n").filter { $0.range(of: #"^\s*[-*+]\s"#, options: .regularExpression) != nil }
        XCTAssertEqual(classes.map { String($0.prefix(9)) }, ["   - (a) ", "   - (b) ", "   - (c) "])
        XCTAssertEqual(try section(Self.heading, in: try rules()), Self.rule)
    }

    // spec-example: device-check-calendars / the clean-up of the stale-read run
    func testTheCleanUpOfTheStaleReadRun() throws {
        let gate = try section("## Release gate：搬移讓系列換了 identifier", in: try rules())
        assertOnce(Self.staleReadCleanUp, in: gate)
        assertOnce(Self.staleReadEnd, in: gate)
    }

    // spec-example: device-check-calendars / two calendars of one name
    func testTheSectionsThatNeedOneName() throws {
        assertOnce(Self.duplicates, in: try section("## Release gate：find_duplicate_events（#437）", in: try rules()))
        assertOnce("6. 同第 5 步，但 `--cli` 在 `undo` 之前先建一個與 D 同名的新清單：仍是 `kept: 2`（同名的清單不算，#242）；", in: try section("## Release gate：batch undo 的部分還原（#287）", in: try rules()))
        assertOnce("3. 對同名再 `create_calendar` 一次（回傳既有日曆）：`undo_history` 沒有多一筆。", in: try section("## Release gate：行事曆操作與單純 copy_event", in: try rules()))
    }

    // MARK: - The passages

    private static let rule = #"""
        ## 裝置檢查的拋棄式日曆與清單：只寫、只刪這一次建立的（#687）

        每一節 Release gate 建立、刪除、查核拋棄式日曆與提醒事項清單（以下都叫日曆）時照這一節做；那一節的句子與這裡不同時，以這裡為準。

        1. **名稱**：含那一節的 issue 號與這一次才有的字尾（日期、時間與序號，例如 `#544 1228-0512 a`）。同一次執行裡，用過的名稱不再用，刪掉的也一樣。
           改名後的名稱也要含同一個 issue 號與字尾。步驟本身要驗同名的只有三處，不受這一項限制：#437 第 1 步、#273 第 3 步、#287 第 6 步。
        2. **建立**：先用 `list_calendars`（不帶 `type`）在本機查，有同名的日曆或清單（不分大小寫）就換一個字尾。然後用 `create_calendar` 建立：
           - 回的 `action` 是 `created`：在本機記下 `id`、名稱與之後改成的名稱。只有這樣的才是這一次建立的。
           - 回別的，或沒有回應：不算這一次建立的，不寫、不刪，也不用它回的 `id`。在本機記下那個名稱，做到的這一步停下；要重做就換一個字尾，從頭做。
             #273 第 3 步要驗的就是這個回應，照那一步做。
           步驟寫明由使用者手動建的（例如 Google 來源的）：由使用者指出剛建好的是哪一個，在本機記下它的 `id`。那一節寫明時可以寫入它，只由使用者刪。
        3. **刪除**：不論做完、停下或失敗，都用 `delete_calendar` 依記下的 `id` 刪掉這一次建立的，每個一次，只刪這些。
           那一節自己寫了收尾步驟時（#537 的 GC、GD），刪除就是那些步驟，照它們的旗標，不另外再刪。
        4. **查核**：刪除之後隔一分鐘以上，用 `list_calendars` 數兩次，日曆與提醒事項清單都數。**只數，不寫，也不再刪**。結果在本機過濾，只看 `id` 是記下的，
           或名稱含那一節 issue 號的；其他日曆的名稱、`id` 與來源不顯示、不記下。
        5. **數到的每一個**，依序對照，第一個符合的就是。這是封閉列舉，只有這三類，不得依性質相似類推：
           - (a) `id` 是記下的（使用者手動建的也算）：它還在。在本機記下、交給維護者，這次查核不通過。
           - (b) `id` 沒有記下，名稱與本機記下的某一個相同：可能是刪掉的日曆以新的 `id` 回來（iCloud，#416、#532），也可能是別人建的，從名稱分不出。
             在本機記下、交給維護者，這次查核不通過。
           - (c) 其他：不是這一次建立的，不影響這次查核。
           兩次都沒有 (a)、(b) 就通過。
        6. **公開的紀錄**只寫數目與屬於上面哪一類，不寫 `id`、來源與名稱。那一節另外寫明可以寫的（拋棄式事件的標題、真假值、識別碼的形狀）照那一節。

        """#

    private static let staleReadCleanUp = #"""
        結束時收拾第 a 步回 `created` 的日曆（這一輪停在哪一步都照做；回 `skipped` 的同名日曆不是這一輪建的，不碰）：
        1. 對每一個這樣的日曆各自做第 1 到 3 步。用 `--cli` 的 `list_events` 一次，`calendar_id` 是第 a 步的 `created` 回應給的那一個（不用名稱：名稱對不上時會不分大小寫再比一次，可能讀到別的日曆），範圍從 T 的第一場那一天（T 還沒建時從執行當天之前七年）到執行當天之後一年，`fields` 同第 c 步，`limit` 10000：
           回應沒有 `truncated` 這個鍵（只有列被截掉時才帶 `truncated: true`，這時 `event_count` 大於 `events` 的列數）。有這個鍵時停下，不刪，記在本機，私下交給維護者。回應的 `message` 以「Calendar not found: 」開頭時，這個日曆已經不在，不必做第 2、3 步，不算留下的；
           回其他錯誤時沒有讀到事件，不做第 2、3 步，這個日曆留著，記在本機，私下交給維護者。
        2. T 還沒建時跳過這一步。用 `--cli` 依讀到的 id 刪掉標題 T 的事件：系列以它的識別碼呼叫 `delete_event` span `all`，一次性事件以它的識別碼呼叫 `delete_event`。
           有任何一次回錯誤或沒有回應時不重試，照樣做第 3 步：還有事件時它會拒絕，那個日曆就留下。
        3. 用 `--cli` 對每一個這樣的日曆呼叫一次 `delete_calendar`，`id` 是第 a 步的 `created` 回應給的那一個，帶 `require_empty: true`：它在現在前後約 200 年內找事件，空的日曆（找不到任何事件）通過並被刪掉。
           範圍只能確認讀到的那一段，所以是否只剩這一輪的事件由這一步判定（它看得到的是上面的範圍裡、已同步到這台 Mac 的事件），不由第 1 步的讀取判定。
           回應的 `message` 以「Calendar not found: 」開頭時，這個日曆已經不在，不算留下的。被拒絕時（回應的 `message` 以「Refusing to delete the calendar:
           require_empty is set and it holds at least」開頭，表示裡面還有事件；或以「Refusing to delete the calendar」開頭的其他拒絕），以及回應是其他錯誤時
           （`--cli` 的錯誤回應是 `{"error":true,"message":"…"}`，`message` 是別的文字，例如沒有權限的說明）或沒有回應時，都不要再刪，也不要拿掉
           `require_empty` 再刪，記在本機，私下交給維護者；這個日曆照留下的處理，見本節最後一段。
        4. 第 d 步把 T 搬進了 GC、GD 以外的日曆時，上面三步找不到它：由使用者在行事曆 App 刪掉那個系列，`--cli` 不去別的日曆找。使用者說刪掉了、找不到或刪不掉，照說的在本機記下；後兩種交給維護者，收尾不算清乾淨。
        """#

    private static let staleReadEnd = #"""
        結束後照〈裝置檢查的拋棄式日曆與清單〉一節刪掉與查核（GA、GB 與另一個帳號的那個由使用者刪）。GC、GD 只照「列出 holder 的舊狀態」那一輪的收尾規則刪，
        那裡留下的日曆不再刪，查核時照那一節屬於 (a)。
        """#

    private static let duplicates = #"""
        1. **兩個帳號同名**（有第二個來源時）：先用 `create_calendar` 在預設來源建拋棄式日曆（名稱含 `#437`），再由使用者在 Calendar.app 於第二個來源
           手動建同名的一個（順序反過來時 `create_calendar` 會回 `skipped`）。由使用者指出他建的是哪一個，兩邊各用 `create_event` 帶 `calendar_id` 建同標題同時間的事件 →
           `find_duplicate_events` 的 `calendar_names` 只給那個名稱：`duplicate_count` 是 1，`calendars_checked`
           列出 `<名稱> (<來源>)` 兩筆，配對兩邊的 `calendar_source` 不同。
        """#
}
