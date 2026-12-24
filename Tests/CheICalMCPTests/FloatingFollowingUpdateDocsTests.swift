import XCTest

/// #550: the documents say that the update is refused where an edited occurrence's `/RID=` reads two
/// ways, and what that leaves out (an occurrence that reads back with a zone of its own). Each phrase
/// occurs exactly once in its document.
final class FloatingFollowingUpdateDocsTests: XCTestCase {
    private func text(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let body = try text(relative)
        for phrase in phrases {
            XCTAssertEqual(body.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    func testTheReadmesSayTheUpdateIsRefusedAndWhatIsNotCovered() throws {
        try assertOnce(["`update_event` with span `future` through such an identifier is refused, writing nothing, for an occurrence that is timed and has no time zone of its own",
                        "Span `all` through the series' first occurrence edited on its own (its own identifier, or the series' identifier) makes the same save from that occurrence and is not refused by this check; that was not measured in this shape.",
                        "In a timed series with no time zone the refusal gives no such route: in its place it says that the call is refused for a timed occurrence with no time zone of its own when the occurrence that call would save carries `/RID=` digits at the end of its identifier or external identifier that give two different instants on this Mac (read as an instant and as its original wall-clock time written as UTC, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0) (#550), and that without such digits this check does not refuse it;",
                        // #652: what span `this` refuses on one occurrence, and the update is not refused without readable digits.
                        "it names `update_event` with span `this` for that occurrence only, says that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, whose routes it does not repeat, as neither was measured for an occurrence whose `/RID=` reads two ways (the one for a rule goes through the series' identifier; the one for a `calendar_name` names, within one account, `move_events_batch` with span `this`, and across accounts gives routes for the whole series)",
                        "for an occurrence that is timed and has no time zone of its own when its `/RID=` digits give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#550, the maintainer's decision)",
                        "Without `/RID=` digits this server can read, it does not refuse the update either.",
                        "so that call may still go ahead there. Where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse the update, and what the update does there was not measured."],
                       in: "README.md")
        try assertOnce(["就是如此），經它的 ID 做 span `future` 的 `update_event` 會被拒絕，什麼都不寫（#550，維護者的決定）",
                        "經系列第一個被單獨修改的場次做 span `all`（用它自己的 ID，或用系列識別碼）是從那個場次做同一個儲存，不會被這個檢查拒絕，這種形狀沒有量過。",
                        "沒有時區的非全天系列，訊息不給這條路，改說：場次是計時事件、本身沒有時區",
                        "沒有那些數字時這個檢查不拒絕；只改那個場次用 `update_event` 的 span `this`：store 把那個場次回報為單獨修改過時，span `this` 在那裡會拒絕重複規則或 `clear_recurrence`、把那個計時場次改成全天（#564）、換成別的日曆的 `calendar_name`，各有自己的訊息，這則訊息不重述它們給的路",
                        "沒有 `/RID=` 數字的場次，這個檢查也不拒絕這個更新。",
                        "所以那裡的呼叫仍可能照常執行。兩種讀法是同一個瞬間時（例如時差是 0、又不在夏令時間切換時），這個檢查不拒絕這個更新，更新在那裡的結果沒有量過。"],
                       in: "README_zh-TW.md")
        for readme in ["README.md", "README_zh-TW.md"] {
            let body = try text(readme)
            XCTAssertFalse(body.contains("which takes no recurrence rule, `calendar_name` or `all_day` there"), readme)
            XCTAssertFalse(body.contains("那裡不能帶重複規則、`calendar_name` 或 `all_day`"), readme)
            // #652 verify round 1: the condition is the two readings, not the offset at an original time this server does not identify.
            XCTAssertFalse(body.contains("wherever this Mac's offset from UTC is not 0 at that occurrence's original time"), readme)
            XCTAssertFalse(body.contains("而這台 Mac 在該場次原本的時間與 UTC 的時差不是 0 時"), readme)
            XCTAssertFalse(body.contains("with an answer that names what to use instead"), readme)
        }
        // #667: offset 0 is an example of one instant, not its definition; checked in the update paragraph it was in.
        let zhUpdate = try XCTUnwrap(DocSections.line(of: try text("README_zh-TW.md"), startingWith: "- 每一則 span `future` 的拒絕訊息"))
        XCTAssertFalse(zhUpdate.contains("兩種讀法是同一個瞬間時（時差是 0"))
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` update through an edited occurrence whose `/RID=` reads two ways is refused** (#550",
                        "whether #550's occurrences read back that way after their series got its zone was not measured, so the measured call may still go ahead.",
                        "A right call can now be refused: an update through an occurrence moved later in a series with no time zone (gate cell 8, A2) went ahead on `main`.",
                        "Span `all` is not refused by this check: through the first occurrence edited on its own (its own identifier, or the series' identifier by the #428 route) it makes the same save with span `future` from that occurrence, which was not measured in this shape.",
                        "The refusal names `update_event` with span `this` for that occurrence only (where the store reports that occurrence as edited on its own, span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own; the refusal does not repeat the routes the answers for a rule and for a `calendar_name` give, as neither was measured for such an occurrence) and Calendar for the series or the part of it from an occurrence on.",
                        // #652: the entry's title on its own (other entries may come above it, verify round 2).
                        "- **Texts that describe the #549 and #550 refusals state their condition and what span `this` refuses on one occurrence** (#652, wording only): ",
                        "and that without them this check does not refuse the call; the previous wording made a nonzero offset from UTC sound sufficient.",
                        "Release gate cell 8 says the same in short: the digits read as two different instants, and without them no refusal.",
                        "these texts and the #549 entry below say the check does not refuse; they no longer say so of offset 0 alone.",
                        "The zh README's #549 paragraph and the delete bullet of gate cell 8 now say the occurrence is timed, as the English texts did.",
                        "The refusal texts do not repeat those answers' routes because neither was measured for an occurrence whose `/RID=` reads two ways",
                        "The refusal constants describe that move without naming the tool, while the README and the `update_event` description name it with the same caveat and no date. The #532 move row still gives that move with the day it prints, without the caveat (#666).",
                        // #667: the entry's title, and the reason the refusal does not name the tool.
                        "- **Floating span-future refusal texts: the remaining wording from #652's fourth verify round** (#667, wording only): ",
                        "says why the refusal does not name `move_events_batch`: within one account that route needs an `occurrence_dates` day the caller would have to work out (PR #648 round 3)",
                        // #667 verify round 1: the sentence says exactly which negatives are scoped.
                        // #680 item 1: the list names every place #667 scoped, the #553 gate section and the #667 entry included.
                        "The negative pins this change touches check a replaced phrase only where it was: in the #550 gate section, the #553 gate section, cell 8 in the #532 section, the last line of the #549 gate in its section, the two zh README paragraphs, and the #549, #652 and #667 entries; older negatives in the same test classes still read whole files."],
                       in: "CHANGELOG.md")
        let changelog = try text("CHANGELOG.md")
        // #667: scoped to the #652 entry, so a sentence elsewhere that uses the phrase does not fail this test.
        let entry = try XCTUnwrap(DocSections.line(of: changelog, startingWith: "- **Texts that describe the #549 and #550 refusals state their condition and what span `this` refuses on one occurrence** (#652, wording only): "))
        XCTAssertFalse(entry.contains("(the same rule)"), "#652 verify round 2: that reason does not hold for the #532 move row")
        XCTAssertFalse(entry.contains("Where the two readings are one instant (at offset 0"), "#667: offset 0 is an example")
        let entry667 = try XCTUnwrap(DocSections.line(of: changelog, startingWith: "- **Floating span-future refusal texts: the remaining wording from #652's fourth verify round** (#667, wording only): "))
        XCTAssertFalse(entry667.contains("The docs tests check a replaced phrase only in the section or entry it belonged to."), "#667 verify round 1")
        XCTAssertFalse(entry667.contains("in the #550 gate section, cell 8 in the #532 section"), "#680 item 1: the #553 gate section is listed")
        XCTAssertFalse(entry667.contains("and the #549 and #652 entries;"), "#680 item 1: the #667 entry is listed")
        // The section that holds these entries keeps a blank line after its Changed heading (#652 verify round 1).
        // It was [Unreleased] when the entries were written and is [1.24.0] since that release.
        let section = try XCTUnwrap(changelog.components(separatedBy: "\n## [").first { $0.hasPrefix("1.24.0]") })
        XCTAssertTrue(section.contains("### Changed\n\n- "))
        XCTAssertTrue(section.contains("(#667, wording only)"))
    }

    /// A section of the release gate: from its heading to the next `## ` heading (`DocSections`).
    private func gateSection(_ heading: String) throws -> String {
        let section = try XCTUnwrap(DocSections.section(of: try text(".claude/rules/mcp-binary-version-testing.md"), heading: heading),
                                    "the heading occurs once: \(heading)")
        XCTAssertFalse(section.isEmpty, heading)
        return section
    }

    /// The #550 section of the release gate.
    private func gateSection550() throws -> String {
        try gateSection("## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）")
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）",
                        "整個系列或從某一場起的部分用行事曆 App（#550 修正後）",
                        "記下之後的場次在哪一天（#550 的量測形狀，這個修正沒有涵蓋）",
                        "**`56d8d8c9` 之前的簽章 build 只用來替系列設時區**",
                        "在有時區系列的訊息裡接在後面的那條路（`For the rest:`）",
                        "只有第 3 場的標題改了（訊息不給經系列 id 的路",
                        "這兩個都不被這個檢查拒絕，做的是同一個從第一場起的 `.futureEvents`",
                        // #652: cell 8 names the readable digits and what span `this` refuses.
                        "改成一段：計時、本身沒有時區、`/RID=` 數字在這台 Mac 上讀成兩個不同瞬間的場次（數字給的牆上時間只出現一次、不被夏令時間切換跳過或重複，而且那時時差不是 0 時，就是如此），那個呼叫會被拒絕（沒有那些數字時不拒絕），",
                        "只改這一場用 `update_event` 的 span `this`（store 把那個場次回報為單獨修改過時，span `this` 拒絕重複規則或 `clear_recurrence`、改成全天（#564）、換成別的日曆的 `calendar_name`，各有自己的訊息；重複規則那一則與 `calendar_name` 那一則給的路在這種場次上都沒有量過，這段不重述）"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕，訊息與有時區的系列相同（兩個方向、#550 那一句）"))
    }

    /// The Example reads the #550 section itself (verify round 2, MEDIUM): each sentence of the order
    /// occurs once in the document and inside that section; the sentences it replaced are not in that
    /// section, and cell 8's replaced sentence is not in the #532 section (#667: a replaced phrase is
    /// checked only where it was, so a correct sentence elsewhere does not fail this test).
    // spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal
    func testTheReleaseGateSectionGivesTheOrderOfTheRefusal() throws {
        let rules = try text(".claude/rules/mcp-binary-version-testing.md")
        let section = try gateSection550()
        for phrase in [
            "拒絕的時機看解析出的物件有沒有自己的重複規則，與 canonical spec 那條 requirement 的分法相同：",
            "沒有自己的重複規則時，檢查的是那個物件本身，拒絕在用它建 undo 紀錄的 snapshot 之前；有自己的重複規則時，必須帶 `occurrence_date`，檢查的是它選出的場次，",
            "拒絕在 snapshot 建好之後、指定任何欄位之前。兩條路都不寫入、也不進 undo。下面做 span `future` 呼叫的步驟都經場次自己的 id，是照第一條路設計的：",
            "這個檢查會拒絕的是第 2、7 步與第 4 步讀回 null 的那一支；第 5 步是對照（場次有時區，不拒絕），第 4 步讀回系列時區的那一支也不拒絕；第 6 步是 span `all`，這個檢查的兩條路都走不到。",
            "iCloud 上被單獨修改過的場次不回報自己的重複規則，所以經它自己的 id 走第一條路；這一節還沒有跑過，這也還沒有在這裡量到。第二條路在兩種情形會拒絕：`occurrence_date`",
            // #667: the second path also reads the caller's identifier (`addressesOneOccurrence`).
            "選到 store 回報為單獨修改過的場次，或呼叫者傳入的 id 本身帶 `/RID=`（場次自己的 id 解析成帶規則的物件）；兩種情形都還要那個場次是計時、本身沒有時區，而且它的識別碼或外部識別碼帶的 `/RID=` 數字讀成兩種時刻",
            // #667 verify round 1: through the series' identifier only the external identifier can carry the digits.
            "（經系列 id 時只有外部識別碼帶得到，因為查找選的是識別碼就是系列 id 的事件）。",
            // #667 verify round 1: the premise ties the offset to the occurrence's time, as the #549 last line does.
            // #680 item 2: to the edited occurrence of each step, since step 4 uses the shape of cell 13 (G).
            "在被修改的場次 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（第 1 到 3 步與第 7 步是第 3 場，第 4 步是第 13 格（G）原地修改的那一場）。",
            "經系列 id 加 `occurrence_date` 在 iCloud 上每次都走第二條路，系列 id 不帶 `/RID=`，查找也只選系列 id 底下的場次，不會選到單獨修改過的場次（#532），",
            "所以不會拒絕；場次自己的 id 解析成帶規則的物件，在 iCloud 上沒有見過，Google 與 Exchange 沒有量過；沒有步驟涵蓋第二條路上的拒絕。這個拒絕是 stateless 的："
        ] {
            XCTAssertEqual(rules.components(separatedBy: phrase).count - 1, 1, "once in the document: \(phrase)")
            XCTAssertEqual(section.components(separatedBy: phrase).count - 1, 1, "once in the #550 section: \(phrase)")
        }
        for gone in ["拒絕在讀紀錄與寫入之前", "經場次自己的 id 時，拒絕在讀 undo 紀錄的 snapshot 之前", "經系列 id 加 `occurrence_date` 時，",
                     "拒絕在從系列讀出那份 snapshot 之後", "有時要帶", "下面的步驟都在 iCloud 上經場次自己的 id 做",
                     // #652 verify round 3: the second path is not "not seen on iCloud"; its refusal is.
                     "第 2、4、5、7 步，都經場次自己的 id", "在 iCloud 上沒有見過，Google 與 Exchange 沒有量過，沒有步驟涵蓋它",
                     // #667: the second path's two cases, and one check on two paths.
                     "第二條路只有在 `occurrence_date`", "選到 store 回報為單獨修改過的場次時才會拒絕", "兩個檢查都走不到",
                     // #667 verify round 1.
                     "而且它的識別碼帶的 `/RID=` 數字讀成兩種時刻", "在時差不是 0 的 Mac 上。",
                     // #680 item 2.
                     "在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上。"] {
            // #667: scoped to the #550 section; generic phrases may occur in other sections.
            XCTAssertFalse(section.contains(gone), "#550 section: \(gone)")
        }
        // Cell 8 sits in the #532 section.
        let cell8 = try gateSection("## Release gate：系列識別碼加日期指到被單獨修改過的場次（#532、#534、#535）")
        XCTAssertFalse(cell8.contains("改成一句：計時"), "#532 section: 改成一句：計時")
        // Other sections may name Google and Exchange; the #550 section does not label its second path by them.
        XCTAssertFalse(section.contains("（Google、Exchange）"), "#550 section labels the second path by source")
    }

    /// #680 item 3: the opening premises of the #549 and #553 gates tie the offset to the time the edited
    /// occurrence's digits give, as their last lines and the #550 premise do; #549's names the occurrence of each step.
    func testTheGatePremisesStateTheOffsetConditionTheSameWay() throws {
        // #553 edits the third occurrence only. #549's step 4 goes through the first occurrence edited on its own
        // (`firstEditedOccurrenceID`, `floatingThroughSeriesDeleteReason`), and in its second series, whose first
        // occurrence was deleted, through the earliest one left, the second (PR #680 verify): the premise names the
        // occurrence of each step, as #550's does.
        let premise553 = "在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（例如 `+08:00`）："
        let premise549 = "在被修改的場次 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（例如 `+08:00`；第 1 到 3 步與第 6 步是第 3 場，第 4 步的第一個系列是第 1 場，第二個系列是第 2 場，也就是第 1 場刪掉後留下的最早一場）。"
        let gate549 = try gateSection("## Release gate：沒有時區的系列經修改場次的 id 做 span `future` 刪除被拒絕（#549）")
        let gate553 = try gateSection("## Release gate：浮動系列的修改場次讓 #503 拒絕時寫明原因（#553）")
        for (name, section, premise) in [("#549", gate549, premise549), ("#553", gate553, premise553)] {
            XCTAssertEqual(section.components(separatedBy: premise).count - 1, 1, "\(name) gate: \(premise)")
            XCTAssertFalse(section.contains("在時差不是 0 的 Mac 上"), "\(name) gate still opens with the bare offset")
        }
        XCTAssertFalse(gate549.contains("在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上（例如 `+08:00`）。"),
                       "#549 gate: step 4 does not go through the third occurrence")
        XCTAssertTrue(try gateSection550().contains("`/RID=` 數字給的時刻與 UTC 的時差不是 0（不在夏令時間切換時）的 Mac 上"))
    }

    /// #680 item 4: the dated notes on the archived tasks of #667 say what `ArchivedChangesDocsTests` does: it
    /// checks that the first change's two requirement headings occur once in the canonical spec, skips the
    /// comparison of their bodies as superseded, and compares the canonical spec with the delta of `idd-667-fix1`.
    func testTheArchivedNotesSayWhichDeltaIsCompared() throws {
        let first = try ArchivedChangesDocsTests.archived("idd-667-floating-refusal-texts-low-findings")
        let fix = try ArchivedChangesDocsTests.archived("idd-667-fix1")
        for change in [first, fix] {
            let tasks = try text(change + "/tasks.md")
            XCTAssertTrue(tasks.hasPrefix("> Note (2026-12-24, #680):"), "\(change)/tasks.md opens with the #680 note")
            let note = try XCTUnwrap(tasks.components(separatedBy: "\n\n").first)
            // PR #680 verify: the headings are still asserted once (`ArchivedChangesDocsTests`
            // `testEveryDeltaRequirementStandsInTheCanonicalSpecWithTheSameText`); only the body comparison is skipped.
            XCTAssertFalse(note.contains("skips the two requirements of"), "\(change): the note overstates what is skipped")
            for needle in ["checks that the heading of each of the two requirements of `idd-667-floating-refusal-texts-low-findings` occurs once in the canonical spec",
                           "skips the comparison of their bodies as superseded",
                           "compares the canonical spec, word for word, with the delta of `idd-667-fix1`"] {
                XCTAssertTrue(note.contains(needle), "\(change): the #680 note must say `\(needle)`")
            }
        }
    }
}
