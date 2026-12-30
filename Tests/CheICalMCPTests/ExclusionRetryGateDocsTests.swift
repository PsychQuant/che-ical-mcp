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
                       "第 1 到 13 列的兩次要相同；第 14 列至多四次重試，各自一組，怎麼比照那一列分類的（1）。",
                       "形狀 O（第 13 列，#591，沒量過）：同標題、每週一 10:00、共三場的舊系列，用 span `this` 刪掉第一場，再用 span `this` 只改第二場的 `notes`。",
                       "13. 以第二場那天為開始、每週、共四場、排除第三週：預期回「沒有檢查」的錯誤，什麼都不寫。",
                       "回應分不出是哪一個原因",
                       "（系列 id 本身被讀成第二場），重試直接對它檢查",
                       "所以回 `skipped` 分不出是哪一條路",
                       "只有它同時有重複規則、標題等於請求的標題、而第一個時段",
                       "才會回 `skipped`，`id` 是舊系列的識別碼",
                       "兩種回應都不寫入。回 `skipped` 是缺陷",
                       "所以回 `skipped` 時這個版本不打 tag，回報到 #591 與 #544。回報時識別碼只寫形狀：`<series id>`（舊系列的識別碼）、`<series id>/RID=…`、`unknown` 或其他。",
                       "第 1 到 13 列的範圍是形狀裡最早一場前七天的 00:00，到形狀建好的系列與請求的系列裡最晚一場後七天的 00:00（請求不帶重複規則時只看建好的系列），兩次相同。",
                       "（只列那個拋棄式日曆，範圍的取法同 #544 一節的第 1 到 13 列，兩次要相同）",
                       "（PR #582 之前的 `main`（`65722b27`）：推得，沒有量過。它不讀 `/RID=` 前面那段識別碼，只看比對到的事件自己有沒有重複規則。",
                       "沒有時回衝突，指名比對到的事件的識別碼與第一個排除日；有時在比對到的事件自己的識別碼下查排除的那一週",
                       "`main` 回衝突，所以這條路上回 `skipped` 是 PR #582 帶進來的",
                       "`main` 也回 `skipped`，這條路上的缺陷是 `main` 原本就有的，不是 PR #582 帶進來的。",
                       "回應分不出是走哪一條，照上面的規則，回 `skipped` 就不打 tag。）",
                       "形狀 D 在 +08:00 以外的主機（第 14 列，#591，沒量過）：**需要使用者在場**。",
                       "代理不要自己改（不用 `systemsetup`、不用 `sudo`）",
                       "開始之前記下原本的設定：是自動設定時區就記「自動」，是固定的時區就把那個時區的名稱也記下來",
                       "先改成 UTC，做完再改成 America/Los_Angeles。",
                       "不論成功、失敗、中斷或取消，最後一律照記下的設定還原：原本是自動就重新打開自動，原本是固定的時區就設回記下的那個時區。中途停下時，先還原再做其他事。",
                       "量測期間不跑其他測試，也不做其他裝置列，也不讓其他會寫行事曆或提醒事項的工作在跑（長駐的 session MCP、其他代理、排程）。",
                       "行事曆的 daemon（store 那一側）在系統時區改了之後，會不會照新的時區讀全天事件，沒有量過。",
                       "只寫日期（不帶時刻與 offset），或寫該時區的 00:00；不要照抄 +08:00 那次帶 offset 的字串，那在 UTC 與 America/Los_Angeles 會落在前一天。",
                       "改第一場 `notes` 的那次 `update_event` 的回答要留著：第 14 列的讀回要看它回的 `action`。",
                       "每次 `--cli` 之前先 `unset TZ`，在同一個 shell 跑 `date`，確認印出的是新的系統時區",
                       "只在 `--cli` 的 process 帶 `TZ=` 不算",
                       "每個時區各用一個新的、名稱含 `#544` 的拋棄式日曆（讀回不符而重做時再用一個），重做形狀 D 的建立與第 10、11 列，做完依 id 刪掉。",
                       "每次重試各自有一組前後的 `list_events`，每一次都和第 14 列寫的讀回用同一個呼叫（同一個 `calendar_name`、同一個 `start_date` 與 `end_date`、同一個 `detail_level`）；兩次怎麼比，照第 14 列分類的（1）；各次不共用一組。",
                       "兩個時區至多四次重試（讀回兩次都不符的時區不做重試）",
                       "以及改第一場 `notes` 那次 `update_event` 的 `occurrence_date`，只寫日期",
                       "14. 兩個時區各自：第 10 列的重試回 `skipped`，`id` 是系列的識別碼（下面讀回那裡定義的 `<shared id>`）；第 11 列回衝突",
                       "另外從第 10 列重試之前的那次 `list_events`（帶 `calendar_name`）記下第一場的識別碼裡 `/RID=` 的數字",
                       "不另外跑沒有限定日曆的讀取。",
                       "系列的判定不讀排除日，排在排除日的檢查之前，所以第 10 列回「沒有檢查」的錯誤、而且兩次 `--cli` 讀到相同的比對結果與系列物件時，第 11 列也回「沒有檢查」的錯誤，不是衝突。",
                       "但第 10、11 列是兩個各自的 `--cli` process，各自重新讀 store",
                       "第 10 列回「沒有檢查」而第 11 列回衝突，或第 10 列回 `skipped` 而第 11 列回「沒有檢查」時，記下兩次的回應與各自重試之前那次 `list_events` 讀到的識別碼，回報到 #591；這兩種回應擋不擋 tag，照下面的分類。",
                       "後者 `list_events` 看不到。",
                       "記下第一場的識別碼裡 `/RID=` 的數字，看是不是那一天的 00:00 UTC",
                       "擋不擋 tag 看做了的每一次重試的回應（至多四次），以及兩次都不符的讀回，依序對照，第一個符合的就是；只有下面四類，不得依性質相似類推：",
                       "回報到 #591、#544 或交給維護者時，識別碼只寫形狀（`<shared id>`、`<shared id>/RID=…`、`<first prefix>`、`<first prefix>/RID=…`、`unknown` 或其他；`<shared id>` 是讀回其餘四場共有的識別碼，`<first prefix>` 是第一場 `/RID=` 前面那段、和 `<shared id>` 不同時的那一段；第一場的識別碼沒有 `/RID=` 而和 `<shared id>` 不同時寫 `<first id>`；其餘四場沒有共有的識別碼時，記下它們不共有一個，第一場不做比對，有 `/RID=` 時寫 `<first prefix>/RID=…`（`<first prefix>` 就是它 `/RID=` 前面那段），沒有時寫 `<first id>`），`notes` 那一項只回報符合或不符合，不貼回應原文，也不貼 `list_events` 的列；`/RID=` 的數字與開始時間是要量的值，照實寫。",
                       "（1）有寫入（包括建出新的系列）：回應的 `action` 是 `created`，或重試前後的 `list_events` 場次數不同，或有場次的標題、開始、結束或識別碼不同：擋 tag。只有其他欄位不同時，再讀一次：第二次讀到的與重試前相同，就是讀取的落差，記下是哪一欄，回報到 #591，照下面的類別繼續對照；仍然不同，或沒有取得這次讀回，就當成有寫入：擋 tag。",
                       "（2）擋 tag，只有下面三種：第 11 列回 `skipped`：回報到 #591 與 #544。",
                       "第 10 列回 `skipped` 而 `id` 不是系列的識別碼，或讀回裡沒有系列的識別碼（其餘四場沒有共有的識別碼）時第 10 列回 `skipped`，不論 `id` 是什麼：回報到 #544 與 #591。`skipped` 是成功的回答，告訴呼叫者事情已經做完；它的 `id` 不是讀回其餘四場共有的那個識別碼時，呼叫者可能接著對機械比對不接受為 `<shared id>` 的識別碼做事（`<first prefix>` 也是：讀回看得到它，但它不是 `<shared id>`），或沒有東西可做（`id` 是 `unknown` 時）。這個比對是機械的，只看是不是同一個識別碼：`unknown` 不是；第一場識別碼 `/RID=` 前面那段和共有的識別碼不同、而 `id` 是那一段時也不是，不另外判斷那一段算不算這個系列。讀回裡沒有共有的識別碼時，讀回無法確認 `skipped` 指名的是這個系列，所以不論 `id` 是什麼都擋 tag。擋 tag 的是沒有指名、或無法確認指名讀回這個系列的成功回答，不論它是怎麼來的；和第 13 列一樣，錯的 `skipped` 擋 tag。",
                       "形狀 D 照設定是 CHANGELOG #544 說的那種比對：比對到的是系列被原地修改的第一場；#544 以那個系列檢查、回 `skipped` 時，`id` 是比對到的事件 `/RID=` 前面那段（它檢查的那個系列）：照設定的形狀（讀回的第一場是 `<shared id>/RID=…`）是 `<shared id>`，讀回的第一場是 `<first prefix>/RID=…` 時是 `<first prefix>`。照設定的形狀下，別的 `id` 不是 #544 對讀回看到的形狀給的回答，可能來自重試讀到的事件和讀回看到的不一樣；讀到的不一樣本身不是擋 tag 的理由：第四類的回應也可能這樣來，不擋 tag。讀回的第一場是 `<first prefix>/RID=…` 時，`id` 是 `<first prefix>` 的 `skipped` 可能正是 #544 對讀回看到的形狀給的回答；它不是 `<shared id>`，照上面的機械比對仍擋 tag。",
                       "別的 `id` 例如可以這樣出現：比對到的事件讀得出自己的重複規則、識別碼不帶 `/RID=`、也不是 detached 時，以它自己的識別碼檢查並回答，那個識別碼不是讀回其餘四場共有的那個識別碼時就是別的 `id`；比對到的事件是 `Y/RID=…`，而 `Y` 讀得出重複規則與請求的標題、第一個時段是請求的開始時間、比對到的是它原地修改的第一場時，以 `Y` 檢查，回 `skipped` 時 `id` 是 `Y`，`Y` 不是那個共有的識別碼時也是別的 `id`；比對到的事件沒有識別碼時，排除日的檢查整段略過，`id` 回 `unknown`。",
                       "比對到的事件是第一場自己的 `<prefix>/RID=…` 時，`skipped` 的 `id` 是 `/RID=` 前面那段 `<prefix>`，所以那個場次自己的識別碼不會是 `id`。",
                       "同一個時區的讀回兩次都不符：記下兩次各是哪一項不符，回報到 #591，那個時區沒有量到，由維護者決定怎麼量。",
                       "（3）第 10 列回 `skipped`、`id` 是系列的識別碼，或第 11 列回衝突、指名系列的識別碼與第三場的日期：預期的結果。",
                       "讀回裡沒有共有的識別碼時，沒有系列的識別碼可比，這兩種回應都不在這一類（第 10 列的 `skipped` 已在第二類）。",
                       "（4）其餘的回應（`created` 已在第一類）：記下來，回報到 #591，不擋 tag。",
                       "它們是「沒有檢查」的錯誤、#534 那句、指名別的識別碼或日期的衝突、讀回裡沒有共有的識別碼時第 11 列指名識別碼的衝突（沒有系列的識別碼可比）、第 10 列的衝突與其他錯誤（有寫入的已在第一類，`skipped` 都在第二、三類），都是不寫入的錯誤，最多讓那個時區的重試多回一次錯誤",
                       "（PR #582 之前的 `main` 在這個形狀也回衝突：在 +08:00 量過（PR #582 的裝置表，第 10、11 列都回衝突），UTC 與 America/Los_Angeles 照 `65722b27` 的程式推得，比對到的第一場沒有自己的規則）。",
                       "第 10 列重試之前的那次 `list_events` 也是形狀 D 的讀回：帶 `calendar_name`，`start_date` 是第一場前七天的 00:00、`end_date` 是第六場後七天的 00:00，都寫成不帶 offset 的日期時間",
                       "讀回通過只有一種情形，下面每一項都成立：正好五個場次；第五週沒有場次；第一、二、三、四、六週各有一個場次；形狀 D 設定時改第一場 `notes` 的那次 `update_event`（span `this`）回的 `action` 是 `updated`（那次的回答要留著）；讀回裡第一週那一場的 `notes` 是那次寫的 `#544 shape D`，其餘四場都沒有這個值（沒有 `notes`，或是別的值）。讀回通過時，第一場就是第一週那一場，其餘四場就是第二、三、四、六週那四場，兩者一定有定義。各場的識別碼照下面的規則只記形狀，不在通過條件裡：預期第一場是 `<shared id>/RID=…`、其餘四場都是同一個 `<shared id>`；不是這樣時（例如第一場是 `<first prefix>/RID=…`，或第一場的識別碼沒有 `/RID=`，這時也沒有 `/RID=` 的數字可記，記下沒有），記下哪裡不同（照下面只寫形狀的回報規則，連同這個時區之後的結果一起回報到 #591），照樣做第 10、11 列，識別碼的形狀本身不擋 tag。系列的識別碼（這一列開頭與下面說的都是它），是讀回裡其餘四場共有的那個識別碼，回報時寫成 `<shared id>`，不論第一場的識別碼長什麼樣；四場沒有共有的識別碼時，讀回裡沒有系列的識別碼，第 10、11 列的回應照下面分類裡寫明這種讀回的規則處理。",
                       "讀回不是這樣時（通過條件的任何一項不成立；識別碼的形狀不算），這個時區的這一次不算數：不做第 10、11 列，記下不符的是哪一項（照下面只寫形狀的回報規則，連同這個時區之後的結果一起回報到 #591），依 id 刪掉那個日曆，換一個名稱同樣含 `#544`、字尾不同的拋棄式日曆（`create_calendar` 遇到同名的日曆會回那個既有的日曆），重做一次形狀 D 的整個設定（建立，以及改第一場 `notes` 的那次 `update_event`）與讀回。",
                       "形狀 D 設定時改第一場 `notes` 的那次 `update_event`（span `this`）回的 `action` 是 `updated`（那次的回答要留著）",
                       "讀回通過時，第一場就是第一週那一場，其餘四場就是第二、三、四、六週那四場，兩者一定有定義。",
                       "再用 span `this` 只改第一場的 `notes`，寫成 `#544 shape D`。建立的呼叫不帶 `notes`，所以第 10、11 列照建立的呼叫做的重試也不帶。",
                       "第二次讀回仍不是這樣時，不做第 10、11 列，照下面的第二類處理。",
                       "各自重新讀 store（以標題與開始時間找重複事件的那次查詢，以及不 refresh 的系列物件）",
                       "11. 排除第五場與第三場：衝突，指名系列的識別碼與第三場的日期。排除日照這個順序寫，第五場在前：檢查照請求的順序、停在第一個還在的排除日，",
                       "順序反過來時，建立時沒有排除掉第五場的形狀 D 也會回指名第三場的衝突，看起來和預期的結果一樣。",
                       "第 13、14 列是 PR #582 verify 第三輪留下的兩項（#591），還沒做過"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertNil(text.range(of: "重做下面十一列"))
        // #656: the sentences these rows replaced are gone.
        for gone in ["（`main` 回衝突：推得，沒有量過。", "第 11 列也會回「沒有檢查」的錯誤", "回「沒有檢查」或衝突只回報到 #591"] {
            XCTAssertNil(text.range(of: gone), gone)
        }
        // #663: the phrases rows 11, 13 and 14 replaced are gone.
        for gone in ["因此照上面的規則",
                     "排在排除日的檢查之前，所以兩次 `--cli`",
                     "這兩種都不寫入，不擋 tag",
                     "（重複的查詢",
                     "擋不擋 tag 看四次重試各自的回應，依序對照",
                     "（4）不屬於上面三類的回應",
                     "記下回應，回報到 #591，不擋 tag，最多讓",
                     "在這個形狀也回衝突：照 `65722b27`",
                     // #663 fix round 1 (verify round 1, the maintainer's decision of 2026-12-09)
                     "第 14 列有四次重試",
                     "兩個時區共四次重試",
                     "四次不共用一組",
                     "以及不合的讀回",
                     "（2）第 11 列回 `skipped`：擋 tag",
                     "（4）其他結果",
                     "只有下面三種，各自的理由不同",
                     "第 10 列之前的讀回不是五個",
                     "#578 修掉的那種回應",
                     "另外回報到 #578",
                     "同一次 `list_events` 也要讀到五個場次",
                     "照下面的第四類處理",
                     // #663 fix round 2 (verify round 2, rows 1 and 2)
                     "別的 `id` 只有兩種",
                     "違反 #544 的契約",
                     "走的是 #544 的路",
                     // #663 fix round 3 (the maintainer's decision (A) of 2026-12-10)
                     "可能來自重試讀到的事件和讀回看到的不一樣。",
                     // #663 fix round 3 (the maintainer's decisions (B), (C) and (D) of 2026-12-10)
                     "第一場的識別碼是 `<series id>/RID=…`，其餘四場的識別碼都是同一個 `<series id>`；這個",
                     "（上面任何一項不同）",
                     "指名讀回沒有看到的系列",
                     "不是讀回的 `<series id>` 時",
                     // #663 fix round 4 (verify round 4; the maintainer's decision (E) of 2026-12-10)
                     "讀回通過只有一種情形：正好五個場次，第五週沒有場次。",
                     "（場次數或第五週不同）",
                     "呼叫者會接著對那個 `id` 做事",
                     "所以別的 `id` 不是 #544 對讀回看到的形狀給的回答。",
                     "下面說的系列的識別碼，",
                     "識別碼只寫形狀（`<series id>`",
                     "重做一次形狀 D 的建立與讀回。",
                     "每次重試各自有一組前後的 `list_events`（帶 `calendar_name`",
                     // #663 fix round 5 (verify round 5)
                     "#544 以系列檢查、回 `skipped` 時，`id` 是系列的識別碼。",
                     "呼叫者可能接著對讀回所示以外的系列做事",
                     "比對到第一場自己的 `<series id>/RID=…` 時",
                     "讀回裡第一週那一場的 `notes` 是那次寫的值",
                     // #663 fix round 6 (verify round 6)
                     "`id` 是它檢查的系列的識別碼",
                     "讀回無法確認是這個系列的識別碼做事",
                     // #663 fix round 7 (the maintainer's decision (F): the calendar rules moved to #687)
                     "這一列的每一次 `create_calendar`",
                     "第 14 列有 `create_calendar` 回 `skipped`",
                     "這個新日曆的建立也要回 `created`"] {
            XCTAssertNil(text.range(of: gone), gone)
        }
    }

    /// The rows name the pure tests that cover the server's side of each shape.
    func testTheCitedTestsExist() throws {
        let tests = try read("Tests/CheICalMCPTests/ExclusionRetryTargetTests.swift")
        for name in ["testALaterOccurrenceEditedInPlaceIsNotChecked", "testAnAllDayFirstOccurrenceIsReadOnTheHostDay", "testAMatchWithRulesIsCheckedAgainstItself"] {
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

    // spec-example: device-check-calendars / the range of a retry row and a difference between its readings
    func testEachRetrySectionHasItsSentencesOnce() throws {
        let text = try read(".claude/rules/mcp-binary-version-testing.md")
        func section(_ start: String) throws -> String {
            let from = try XCTUnwrap(text.range(of: start), start)
            let to = text.range(of: "\n## ", range: from.upperBound..<text.endIndex)?.lowerBound ?? text.endIndex
            return String(text[from.lowerBound..<to])
        }
        let retry = try section("## Release gate：重試的比對是系列被單獨修改過的第一個場次（#544）")
        let create = try section("## Release gate：重複系列的重試與被單獨修改過的第一個場次（#578）")
        let ofRetry = ["第 1 到 13 列的兩次要相同；第 14 列至多四次重試，各自一組，怎麼比照那一列分類的（1）。第 1 到 13 列的範圍是形狀裡最早一場前七天的 00:00，到形狀建好的系列與請求的系列裡最晚一場後七天的 00:00（請求不帶重複規則時只看建好的系列）",
                       "（1）有寫入（包括建出新的系列）：回應的 `action` 是 `created`，或重試前後的 `list_events` 場次數不同，或有場次的標題、開始、結束或識別碼不同：擋 tag。只有其他欄位不同時，再讀一次：第二次讀到的與重試前相同，就是讀取的落差，記下是哪一欄，回報到 #591，照下面的類別繼續對照；仍然不同，或沒有取得這次讀回，就當成有寫入：擋 tag。",
                       "`start_date` 是第一場前七天的 00:00、`end_date` 是第六場後七天的 00:00",
                       "回報時識別碼只寫形狀：`<series id>`（舊系列的識別碼）、`<series id>/RID=…`、`unknown` 或其他。",
                       "`/RID=` 的數字與開始時間是要量的值，照實寫。"]
        let ofCreate = ["（只列那個拋棄式日曆，範圍的取法同 #544 一節的第 1 到 13 列，兩次要相同）"]
        for (sentences, own, other) in [(ofRetry, retry, create), (ofCreate, create, retry)] {
            for sentence in sentences {
                XCTAssertEqual(own.components(separatedBy: sentence).count - 1, 1, sentence)
                XCTAssertFalse(other.contains(sentence), sentence)
                XCTAssertEqual(text.components(separatedBy: sentence).count - 1, 1, sentence)
            }
        }
        XCTAssertFalse(retry.contains("只列那個拋棄式日曆），兩次要相同"), "row 14 is not under the equality of rows 1 to 13")
    }
}
