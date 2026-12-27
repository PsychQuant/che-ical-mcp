import XCTest

/// #687: the release gates create throwaway calendars and lists by name and delete them at the end. One closed rule
/// says which ones a run may write into and delete, and how its closing count is read; every gate section follows it.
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

    private func assertInOrder(_ phrases: [String], in text: String, line: UInt = #line) {
        var from = text.startIndex
        for phrase in phrases {
            guard let found = text.range(of: phrase, range: from..<text.endIndex) else { return XCTFail(phrase, line: line) }
            from = found.upperBound
        }
    }

    // spec-example: device-check-calendars / the rule stands once, before the gates
    func testTheRuleStandsOnceBeforeTheGates() throws {
        let text = try rules()
        XCTAssertEqual(text.components(separatedBy: Self.heading).count, 2)
        let rule = try XCTUnwrap(text.range(of: Self.heading)), gate = try XCTUnwrap(text.range(of: "\n## Release gate"))
        XCTAssertLessThan(rule.lowerBound, gate.lowerBound)
        assertInOrder(["每一節 Release gate 建立、刪除、查核拋棄式日曆與提醒事項清單", "以這裡為準。",
                       "1. **名稱**：含那一節的 issue 號與這一次才有的字尾（日期、時間與序號，例如 `#544 1228-0512 a`）。", "用過的名稱不再用，刪掉的也一樣。",
                       "這三處：#437 第 1 步、#273 第 3 步、#287 第 6 步；",
                       "2. **建立**：先用 `list_calendars`（不帶 `type`，日曆與提醒事項清單都列）在本機查這個名稱，不分大小寫；已經有同名的日曆或清單就換一個字尾",
                       "- `action` 是 `created`：", "新的名稱也記下。", "- 回 `skipped`", "不寫、不刪，也不用它回的 `id`。", "- 回錯誤或沒有回應：", "「結果不明」",
                       "3. **刪除**", "依第 2 項記下的 `id` 刪掉這一次建立的，只刪這些。", "那一節自己寫了收尾步驟時", "它們留下的，這裡不再刪",
                       "4. **查核**", "它也列出提醒事項清單，兩種都要數", "不顯示、不記下。"], in: try section(Self.heading, in: text))
    }

    // spec-example: device-check-calendars / what the closing count finds
    func testWhatTheClosingCountFinds() throws {
        let rule = try section(Self.heading, in: try rules())
        assertInOrder(["5. **數到的每一個**，依序對照，第一個符合的就是。這是封閉列舉，只有這四類，不得依性質相似類推：",
                       "- (a) `id` 是第 2 項記下的：", "這次查核不通過。",
                       "- (b) `id` 沒有記下，但名稱與第 2 項記下、由這一次建立的某一個完全相同（改名前後的名稱都算），而且同樣是日曆或同樣是清單：", "帶 `require_empty: true`", "沒有了就通過", "不拿掉 `require_empty`", "這次查核不通過。",
                       "- (c) 名稱與第 2 項記下「結果不明」的某一個相同：", "不寫、不刪", "這次查核不通過。",
                       "- (d) 其他：不是這一次建立的。不寫、不刪、不判斷是誰的，不影響這次查核。",
                       "6. **公開的紀錄**只寫數目與屬於上面哪一類"], in: rule)
        let classes = rule.components(separatedBy: "\n").compactMap { line in
            line.range(of: #"^\s*[-*+]\s+\(([a-z])\)"#, options: .regularExpression).map { String(line[$0].dropLast().suffix(1)) }
        }
        XCTAssertEqual(classes, ["a", "b", "c", "d"], "the list is closed")
    }

    // spec-example: device-check-calendars / the clean-up of the stale-read run
    func testTheCleanUpOfTheStaleReadRun() throws {
        let gate = try section("## Release gate：搬移讓系列換了 identifier", in: try rules())
        assertInOrder(["結束時收拾第 a 步回 `created` 的日曆",
                       "1. 對每一個這樣的日曆各自做第 1 到 3 步。", "`calendar_id` 是第 a 步的 `created` 回應給的那一個", "（T 還沒建時從執行當天之前七年）",
                       "以「Calendar not found: 」開頭時，這個日曆已經不在，不必做第 2、3 步，不算留下的；", "回其他錯誤時沒有讀到事件，不做第 2、3 步，這個日曆留著",
                       "3. 用 `--cli` 對每一個這樣的日曆呼叫一次 `delete_calendar`，`id` 是第 a 步的 `created` 回應給的那一個，帶 `require_empty: true`",
                       "以「Calendar not found: 」開頭時，這個日曆已經不在，不算留下的。",
                       "4. 第 d 步把 T 搬進了 GC、GD 以外的日曆時",
                       "結束後照〈裝置檢查的拋棄式日曆與清單〉一節刪掉與查核", "那裡留下、記在本機的日曆不在這裡再刪，查核時不算。"], in: gate)
        XCTAssertFalse(try XCTUnwrap(gate.components(separatedBy: "結束時收拾第 a 步").last).contains("`calendar_name` 為"), "#683: read by identifier")
        for gone in ["用 `--cli` 對 GC、GD 各呼叫一次 `delete_calendar`", "名稱含\n`#537` 的都是 0"] { XCTAssertFalse(gate.contains(gone), gone) }
    }

    // spec-example: device-check-calendars / two calendars of one name
    func testTheSectionsThatNeedOneName() throws {
        let duplicates = try section("## Release gate：find_duplicate_events（#437）", in: try rules())
        assertInOrder(["先用 `create_calendar` 在預設來源建拋棄式日曆", "再由使用者在 Calendar.app 於第二個來源", "`create_event` 帶 `calendar_id`"], in: duplicates)
        XCTAssertTrue(try section("## Release gate：batch undo 的部分還原（#287）", in: try rules()).contains("6. 同第 5 步，但 `--cli` 在 `undo` 之前先建一個與 D 同名的新清單"))
        XCTAssertTrue(try section("## Release gate：行事曆操作與單純 copy_event", in: try rules()).contains("3. 對同名再 `create_calendar` 一次"))
    }
}
