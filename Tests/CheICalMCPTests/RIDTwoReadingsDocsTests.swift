import XCTest

/// #557, #569: the documents say which checks refuse where the two readings of an occurrence's `/RID=` could
/// disagree, and that nothing refused before is accepted. Each phrase occurs exactly once in its document (a
/// `contains()` pin survives a restatement that drifted, the repo's docs-pin rule).
final class RIDTwoReadingsDocsTests: XCTestCase {
    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    func testTheReadmesNameTheFourChecks() throws {
        try assertOnce(["**Checks that refuse where the two readings of an occurrence's `/RID=` could disagree (#557, #569):**",
                        "counts a timed occurrence edited on its own as unmoved only at its instant reading and at the series' time of day in the series' zone",
                        "matches its original day only when both readings (the instant's day, and the digits' UTC date) give it",
                        "Nothing refused before is accepted now; a right call can be refused where the readings disagree. Unit-tested, not run on a device."],
                       in: "README.md")
        try assertOnce(["**`/RID=` 兩種讀法可能不一致時拒絕的檢查（#557、#569）：**",
                        "才算沒有移動。對自己沒有時區的計時場次",
                        "原本拒絕的不會因此放行；兩種讀法不一致時，正確的呼叫也可能被拒絕。只有單元測試，沒有在裝置上跑過。"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogSaysWhatEachCheckDoesAndWhatStaysOpen() throws {
        try assertOnce(["**BREAKING (behavior) — four checks that read an edited occurrence's `/RID=` refuse where its two readings could disagree** (#557, #569)",
                        "so an occurrence moved by exactly this Mac's UTC offset onto the instant reading is no longer taken as unmoved",
                        "Nothing refused before is accepted now; a right call can now be refused where the readings disagree, which stays open on #557 and #569",
                        "(since #569, except for a timed occurrence with no time zone of its own, whose non-midnight digits are compared both ways)"],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateSaysWhatWasNotMeasured() throws {
        try assertOnce(["## Release gate：`/RID=` 兩種讀法可能不一致時拒絕（#557、#569）",
                        "系列沒有時區時單獨修改的場次讀回來有沒有時區，是從程式讀出的（span `this` 不指定時區），沒有量過。"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
    }
}
