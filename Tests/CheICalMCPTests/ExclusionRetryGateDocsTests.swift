import XCTest

/// #591 (PR #582 verify round 3): the two device measurements left by that verify are rows of the
/// #544 release gate, so they are kept after the issue is closed. Each phrase is pinned once, and the
/// tests the rows cite exist.
final class ExclusionRetryGateDocsTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheGateCarriesTheTwoRowsLeftByTheVerify() throws {
        let text = try read(".claude/rules/mcp-binary-version-testing.md")
        for phrase in ["重做下面十三列（第 5 列已移除）",
                       "第 14 列有四次重試，各自一組。",
                       "形狀 O（第 13 列，#591，沒量過）：同標題、每週一 10:00、共三場的舊系列，用 span `this` 刪掉第一場，再用 span `this` 只改第二場的 `notes`。",
                       "13. 以第二場那天為開始、每週、共四場、排除第三週：預期回「沒有檢查」的錯誤，什麼都不寫。",
                       "回應分不出是哪一個原因",
                       "只有它同時有重複規則、標題等於請求的標題、而第一個時段",
                       "才會回 `skipped`，`id` 是舊系列的識別碼",
                       "兩種回應都不寫入。回 `skipped` 是缺陷",
                       "所以回 `skipped` 時這個版本不打 tag，回報到 #591 與 #544。",
                       "（`main` 回衝突：推得，沒有量過。PR #582 之前的 `main` `65722b27`",
                       "形狀 D 在 +08:00 以外的主機（第 14 列，#591，沒量過）：**需要使用者在場**。",
                       "代理不要自己改（不用 `systemsetup`、不用 `sudo`）",
                       "改之前先記下原本是「自動設定時區」還是固定的時區，再關掉自動",
                       "全部做完照原本的設定還原，原本是自動就重新打開自動。",
                       "量測期間不跑其他測試，也不做其他裝置列。",
                       "每次 `--cli` 之前先 `unset TZ`，在同一個 shell 跑 `date`，確認印出的是新的系統時區",
                       "只在 `--cli` 的 process 帶 `TZ=` 不算",
                       "每個時區各用一個新的、名稱含 `#544` 的拋棄式日曆，重做形狀 D 的建立與第 10、11 列，做完依 id 刪掉。",
                       "每次重試各自有一組前後的 `list_events`（帶 `calendar_name`，只列那個拋棄式日曆），兩次要相同；四次不共用一組。",
                       "14. 兩個時區各自：第 10 列的重試回 `skipped`，`id` 是系列的識別碼；第 11 列回衝突",
                       "另外從第 10 列重試之前的那次 `list_events`（帶 `calendar_name`）記下第一場的識別碼裡 `/RID=` 的數字",
                       "不另外跑沒有限定日曆的讀取。",
                       "第 11 列也會回「沒有檢查」的錯誤，不是衝突：系列的判定排在排除日的檢查之前",
                       "後者 `list_events` 看不到。",
                       "第 13、14 列是 PR #582 verify 第三輪留下的兩項（#591），還沒做過"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertNil(text.range(of: "重做下面十一列"))
    }

    /// The rows name the pure tests that cover the server's side of each shape.
    func testTheCitedTestsExist() throws {
        let tests = try read("Tests/CheICalMCPTests/ExclusionRetryTargetTests.swift")
        for name in ["testALaterOccurrenceEditedInPlaceIsNotChecked", "testAnAllDayFirstOccurrenceIsReadOnTheHostDay"] {
            XCTAssertEqual(tests.components(separatedBy: "func \(name)()").count - 1, 1, name)
        }
        // Row 13 rests on the assertion that a series object whose first slot is within 0.5 s of the
        // requested start is checked.
        // Read as raw text (`SourcePins.body` blanks string literals), up to the next test function.
        let start = try XCTUnwrap(tests.range(of: "func testALaterOccurrenceEditedInPlaceIsNotChecked() {"))
        let end = tests.range(of: "\n    func ", range: start.upperBound..<tests.endIndex)?.lowerBound ?? tests.endIndex
        let body = String(tests[start.lowerBound..<end])
        XCTAssertEqual(body.components(separatedBy: "series: Lookup(facts(firstStart: requested.addingTimeInterval(0.5))).read),\n                       .series(id: \"S\", zone: nil))").count - 1, 1)
    }
}
